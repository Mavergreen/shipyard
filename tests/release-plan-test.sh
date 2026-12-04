#!/bin/sh
# platform: host-agnostic
# spec: scripts/release-plan.sh -- PRs never publish, version decisions have one authority, state identity is not version equality.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/release-plan-test.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo;policy_fixture "$r"
printf '# Ingredients\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' > "$r/INGREDIENTS.md"
printf '1.2\n' > "$r/UPSTREAM_VERSION"
git -C "$r" add .
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture
context() {
 model=$1;event=$2;ref=$3;local_release=$4;reconcile=$5;completeness=$6
 { printf 'schema\tshipyard-release-context/v1\n'
 printf 'identity\tproduct\twidget\nidentity\trepository\t%s\n' "${repository:-Mavergreen/widget}"
 printf 'identity\tmodel\t%s\nidentity\tevent\t%s\nidentity\tref\t%s\n' "$model" "$event" "$ref"
 printf 'identity\tlocal-release\t%s\nidentity\treconcile\t%s\n' "$local_release" "$reconcile"
 printf 'identity\tpackage\tfalse\nidentity\tmodern-smoke\ttrue\nidentity\treleases-complete\t%s\n' "$completeness"
 if [ -n "${released:-}" ];then printf '%s\told-tag\t%s\n' "${release_record:-release}" "$released";fi
 printf 'end\t%s\n' "$((10+${released_count:-0}))"
 } > "$w/context"
}
run() {
 name=$1;expected=$2;shift 2;rm -f "$w/plan"
 rc=0;sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/context" --out "$w/plan" "$@" > "$w/stdout" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name exit $rc, want $expected";cat "$w/error";exit 1; }
 if [ "$expected" = 0 ];then
  sh "$here/scripts/policy/release-plan-format.sh" "$w/plan" || { echo "FAIL: $name invalid output plan";exit 1; }
 fi
 if [ "$expected" != 0 ];then [ ! -e "$w/plan" ] && [ ! -s "$w/stdout" ];fi
}
identity_is() { awk -F '\t' -v key="$1" -v value="$2" '$1=="identity" && $2==key {n++;actual=$3} END{exit !(n==1 && actual==value)}' "$w/plan" || { echo "FAIL: $name expected $1=$2";cat "$w/plan";exit 1; }; }
context deliberate pull_request refs/pull/1/merge false false false
# spec: scripts/release-plan.sh -- strict artifact planning binds the context to one local, literal GitHub origin.
run missing-origin 2 --require-repository-origin
git -C "$r" remote add origin https://github.com/Mavergreen/widget.git
run matching-origin 0 --require-repository-origin
identity_is repository Mavergreen/widget
git -C "$r" remote set-url origin git@github.com:mAVERGREEN/WIDGET.git
run case-variant-origin 0 --require-repository-origin
identity_is repository Mavergreen/widget
git -C "$r" remote set-url origin https://github.com/Mavergreen/other.git
run mismatched-origin 2 --require-repository-origin
git -C "$r" remote set-url origin https://github.com/Mavergreen/widget/extra
run malformed-origin 2 --require-repository-origin
git -C "$r" remote set-url origin https://github.com/Mavergreen/widget.git
git -C "$r" config --local --add remote.origin.url https://github.com/Mavergreen/widget.git
run duplicate-origin 2 --require-repository-origin
git -C "$r" config --local --replace-all remote.origin.url https://github.com/Mavergreen/widget.git
mkdir "$r/subdirectory"
run origin-from-subdirectory 2 --require-repository-origin --root "$r/subdirectory"
grep -F 'repository origin binding requires the complete Git root' "$w/error" >/dev/null

# spec: scripts/release-plan.sh -- the origin must stay bound even when the source snapshot still matches.
mkdir "$w/bin"
command -v git > "$w/bin/git-path"
cat > "$w/bin/git" <<'SH'
#!/bin/sh
set -eu
fixture=${0%/*}
IFS= read -r reader < "$fixture/git-path"
case " $* " in
 *' --get-all remote.origin.url ')
  "$reader" "$@"
  if [ ! -e "$fixture/first-origin" ];then
   : > "$fixture/first-origin"
   "$reader" remote set-url origin https://github.com/Mavergreen/changed.git
  fi ;;
 *' fetch '*|*' ls-remote '*|*' clone '*|*' pull '*|*' push '*)
  : > "$fixture/transport-attempt";exit 99 ;;
 *) exec "$reader" "$@" ;;
esac
SH
chmod +x "$w/bin/git"
PATH="$w/bin:$PATH" run changed-origin 2 --require-repository-origin
[ -e "$w/bin/first-origin" ] && [ ! -e "$w/bin/transport-attempt" ] ||
 { echo 'FAIL: origin recheck did not remain local';exit 1; }
grep -F 'GitHub origin does not match the planned repository' "$w/error" >/dev/null
git -C "$r" remote remove origin
context auto-cut push refs/heads/main false false true
run new-upstream 0
identity_is version 1.2-mavericks.1
identity_is publish yes
identity_is execution-authority none
# spec: scripts/release-plan.sh -- No package does not bypass source, test, artifact or runtime proofs.
for stage in source build portable-tests artifact runtime notes state sign scan modern-smoke final-artifacts publish;do
 awk -F '\t' -v stage="$stage" '$1=="stage" && $2==stage && $3=="required" {ok=1} END{exit !ok}' "$w/plan" || { echo "FAIL: missing $stage prerequisite";exit 1; }
done
awk -F '\t' '$1=="stage" && $2=="scan" && $4=="sign" && $5=="after-attempt" {ok=1} END{exit !ok}' "$w/plan"
# spec: scripts/release-plan.sh -- Consumers must reject a plan that weakens publication prerequisites or the post-sign scan.
cp "$w/plan" "$w/good-plan"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="repository" {$3="Mavergreen/.."} {print}' "$w/good-plan" > "$w/invalid-repository-plan"
rc=0;sh "$here/scripts/policy/release-plan-format.sh" "$w/invalid-repository-plan" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: plan validator accepted a dot-segment repository';exit 1; }
repository=Mavergreen/..
context auto-cut push refs/heads/main false false true
run invalid-repository-context 2
repository=Mavergreen/.github
context auto-cut pull_request refs/pull/1/merge false false true
run profile-repository-context 0
identity_is repository Mavergreen/.github
unset repository
for mutation in drop skip unsigned publish-edge;do
 awk -F '\t' -v mutation="$mutation" 'BEGIN{OFS="\t"}
  $1=="end" {next}
  $1=="stage" && $2=="final-artifacts" {
   if(mutation=="drop")next
   if(mutation=="skip")$3="skipped"
   if(mutation=="unsigned")$4="build"
  }
  $1=="stage" && $2=="publish" && mutation=="publish-edge" {sub(/,final-artifacts/,"",$4)}
  {print;n++} END{print "end",n-1}' "$w/good-plan" > "$w/mutated-final"
 rc=0;sh "$here/scripts/policy/release-plan-format.sh" "$w/mutated-final" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: final inventory $mutation bypass accepted";exit 1; }
done
for mutation in sign scan runtime;do
 awk -F '\t' -v mutation="$mutation" 'BEGIN{OFS="\t"}
  $1=="stage" && $2=="sign" && mutation=="sign" {$3="skipped"}
  $1=="stage" && $2=="scan" && mutation=="scan" {$5="success"}
  $1=="stage" && $2=="publish" && mutation=="runtime" {sub(/,runtime/,"",$4)}
  {print}' "$w/good-plan" > "$w/mutated"
 rc=0;sh "$here/scripts/policy/release-plan-format.sh" "$w/mutated" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: weakened $mutation contract accepted";exit 1; }
done
context auto-cut pull_request refs/pull/1/merge true false false
run pull-request 0
identity_is publish no
context auto-cut push refs/heads/topic true false false
run branch 0
identity_is publish no
context deliberate push refs/heads/main false false false
run deliberate-main 0
identity_is publish no
context deliberate workflow_dispatch refs/heads/topic true false false
run explicit-local 0
identity_is publish yes
identity_is mode local
identity_is version 1.2-mavericks.1
context deliberate workflow_dispatch refs/heads/topic false true true
run reconcile 0
identity_is publish yes
identity_is mode local
# spec: scripts/release-plan.sh -- A matching declared-state marker suppresses a release regardless of its tag/version.
released=$(sh "$here/scripts/release-state.sh" --root "$r");released_count=1
context auto-cut push refs/heads/main false false true
run existing-state 0
identity_is publish no
identity_is reason already-released
# spec: scripts/release-plan.sh -- Fleet transports original bodies; only Shipyard's existing marker reader interprets them.
release_record=release-body
released=$(printf 'notes with %% and a tab\tvalue\n\nMavergreen-State: %s\n' "$(sh "$here/scripts/release-state.sh" --root "$r")" | sh "$here/scripts/policy/format.sh" encode)
context auto-cut push refs/heads/main false false true
run original-release-body 0
identity_is publish no
identity_is reason already-released
released=$(printf 'Mavergreen-State: v2:unknown\n' | sh "$here/scripts/policy/format.sh" encode)
context auto-cut push refs/heads/main false false true
run unreadable-body-marker 0
identity_is publish blocked
release_record=release
released=v2:unknown
context auto-cut push refs/heads/main false false true
run unreadable-state 0
identity_is publish blocked
released=;released_count=0
context auto-cut push refs/heads/main false false false
run unavailable-releases 0
identity_is publish blocked
# spec: scripts/release-plan.sh -- An existing .1 has RELEASE=no; its suffix must never be used as a release decision.
git -C "$r" -c tag.gpgSign=false tag 1.2-mavericks.1
context auto-cut push refs/heads/main false false true
run existing-first-tag 0
identity_is publish no
identity_is reason existing-upstream
# spec: scripts/release-plan.sh -- Manual local release bypasses state gating; reconcile with the same input does not.
released=$(sh "$here/scripts/release-state.sh" --root "$r");released_count=1
context deliberate workflow_dispatch refs/heads/topic true false true
run manual-existing-state 0
identity_is publish yes
identity_is version 1.2-mavericks.2
context deliberate workflow_dispatch refs/heads/topic true true true
run reconcile-existing-state 0
identity_is publish no
identity_is mode local
released=;released_count=0
context unknown push refs/heads/main false false true
run unknown-model 2
# spec: scripts/release-plan.sh -- Closed schemas reject duplicate and incomplete context instead of defaulting release eligibility.
context auto-cut push refs/heads/main false false true
sed '/^end/d' "$w/context" > "$w/truncated";cp "$w/truncated" "$w/context"
run truncated 2
context auto-cut push refs/heads/main false false true
sed '/^end/i\
identity\tmodel\tdeliberate
' "$w/context" > "$w/duplicate";cp "$w/duplicate" "$w/context"
run duplicate 2
printf 'PASS: release-plan\n'
