#!/bin/sh
# platform: host-agnostic
# spec: scripts/lifecycle-preflight.sh -- complete source-bound lifecycle planning never authenticates approval from repository data.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/lifecycle-preflight.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- the lifecycle rule reports registered open-work evidence at the normal preflight.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="open-work-inspected" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: open-work-inspected is absent from implemented policy coverage'
 exit 1
}
awk -F '\t' '$1=="branch-before-ci-only" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: branch-before-ci-only is absent from implemented policy coverage'
 exit 1
}
awk -F '\t' '$1=="publish-predicted" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: publish-predicted is absent from implemented policy coverage'
 exit 1
}
policy_fixture "$w/product";r=$w/product
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm initial
revision=$(git -C "$r" rev-parse HEAD)
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
shasum -a 256 < "$w/source" > "$w/hash";read -r snapshot rest < "$w/hash"
{
 printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\tpush\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n'
 printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\tgit-push\nend\t8\n' "$revision" "$revision" "$snapshot"
} > "$w/proposal"
{
 printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$revision" "$(date +%s)"
 printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\nend\t8\n'
} > "$w/observed"
rc=0
sh "$here/scripts/lifecycle-preflight.sh" --operation push --root "$r" --observed "$w/observed" --proposal "$w/proposal" --out "$w/report" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: complete lifecycle readiness returned $rc";cat "$w/error";exit 1; }
sh "$here/scripts/policy/format.sh" validate "$w/report"
awk -F '\t' '$1=="identity" && $2=="execution-authority" && $3=="none" {n++} END{exit n!=1}' "$w/report" || { echo 'FAIL: lifecycle planner claimed execution authority';exit 1; }
# spec: scripts/lifecycle-preflight.sh -- The remote adapter prepares its own source-bound proposal, never a saved approval.
rc=0
sh "$here/scripts/policy/remote.sh" lifecycle-plan --root "$r" --operation push --repo Mavergreen/widget --repository-id 42 --ref refs/heads/main < "$w/observed" > "$w/remote-report" 2> "$w/remote-error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: remote lifecycle readiness returned $rc";cat "$w/remote-error";exit 1; }
sh "$here/scripts/policy/format.sh" validate "$w/remote-report"
awk -F '\t' '$1=="identity" && $2=="execution-authority" && $3=="none" {n++} END{exit n!=1}' "$w/remote-report"
# spec: scripts/lifecycle-preflight.sh -- Malformed or differently bound metadata cannot produce a partial remote report.
for mode in truncated wrong-repository denied contributor;do
 case "$mode" in
  truncated)sed '$d' "$w/observed" > "$w/remote-input";want=2;;
  wrong-repository)sed 's@Mavergreen/widget@Mavergreen/other@g' "$w/observed" > "$w/remote-input";want=2;;
  denied)sed 's/coverage	issues	complete/coverage	issues	denied/' "$w/observed" > "$w/remote-input";want=2;;
  contributor)sed '$d' "$w/observed" > "$w/remote-input";printf 'issue\t7\talice\tWork\thttps://github.com/Mavergreen/widget/issues/7\nend\t9\n' >> "$w/remote-input";want=2;;
 esac
 rc=0
 sh "$here/scripts/policy/remote.sh" lifecycle-plan --root "$r" --operation push --repo Mavergreen/widget --repository-id 42 --ref refs/heads/main < "$w/remote-input" > "$w/remote-$mode" 2> "$w/remote-error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: remote $mode returned $rc";cat "$w/remote-error";exit 1; }
 case "$mode" in
  truncated|wrong-repository)[ ! -s "$w/remote-$mode" ] || { echo 'FAIL: invalid metadata produced a report';exit 1; };;
  *)sh "$here/scripts/policy/format.sh" validate "$w/remote-$mode";grep -q 'identity.*disposition.*blocked' "$w/remote-$mode" || exit 1;;
 esac
done
# spec: scripts/lifecycle-preflight.sh -- a reviewable report exposes the exact proposed target, base and mutation scope.
awk -F '\t' -v revision="$revision" '
 $1=="identity" {v[$2]=$3}
 END {exit !(v["repository"]=="Mavergreen/widget" && v["repository-id"]==42 && v["ref"]=="refs/heads/main" && v["base-revision"]==revision && v["mutation-scope"]=="git-push")}' "$w/remote-report" || { echo 'FAIL: remote report hides proposed target or scope';exit 1; }
# spec: scripts/lifecycle-preflight.sh -- an explicit proposal cannot contradict its checkout's literal origin.
origin_cases_bad=
preflight_origin() {
 name=$1;want=$2
 rc=0
 sh "$here/scripts/lifecycle-preflight.sh" --operation push --root "$r" --observed "$w/observed" --proposal "$w/proposal" --out "$w/$name.report" > "$w/$name.out" 2> "$w/$name.error" || rc=$?
 if [ "$rc" != "$want" ] || [ -s "$w/$name.out" ];then
  origin_cases_bad="$origin_cases_bad $name=$rc"
 elif [ "$want" = 2 ];then
  [ ! -e "$w/$name.report" ] || origin_cases_bad="$origin_cases_bad $name-published"
 else
  sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 fi
}
git -C "$r" remote add origin git@github.com:maverGREEN/Widget.git
preflight_origin equivalent-origin 0
git -C "$r" remote set-url origin https://github.com/Mavergreen/other.git
preflight_origin conflicting-origin 2
remote_rc=0
sh "$here/scripts/policy/remote.sh" lifecycle-plan --root "$r" --operation push --repo Mavergreen/widget --repository-id 42 --ref refs/heads/main < "$w/observed" > "$w/conflicting-origin.remote" 2> "$w/conflicting-origin.remote-error" || remote_rc=$?
if [ "$remote_rc" != 2 ] || [ -s "$w/conflicting-origin.remote" ];then
 origin_cases_bad="$origin_cases_bad conflicting-remote-origin=$remote_rc"
fi
git -C "$r" remote set-url origin https://github.com/Mavergreen/widget.git
# spec: scripts/lifecycle-preflight.sh -- an origin read that changes during the operation cannot publish a receipt.
mkdir "$w/changing-git"
PREFLIGHT_TEST_GIT=$(command -v git)
PREFLIGHT_TEST_ORIGIN_LOG="$w/origin-read"
export PREFLIGHT_TEST_GIT PREFLIGHT_TEST_ORIGIN_LOG
cat > "$w/changing-git/git" <<'EOF'
#!/bin/sh
set -eu
case " $* " in
 *" --get-all remote.origin.url "*)
  if [ -s "$PREFLIGHT_TEST_ORIGIN_LOG" ];then
   printf '%s
' https://github.com/Mavergreen/other.git
   exit 0
  fi
  printf '%s
' first > "$PREFLIGHT_TEST_ORIGIN_LOG";;
esac
exec "$PREFLIGHT_TEST_GIT" "$@"
EOF
chmod 755 "$w/changing-git/git"
original_path=$PATH
PATH="$w/changing-git:$PATH"
preflight_origin changed-origin 2
PATH=$original_path
git -C "$r" remote remove origin
[ -z "$origin_cases_bad" ] || { echo "FAIL: preflight origin scope:$origin_cases_bad";exit 1; }
grep -Fq 'GitHub origin does not match the planned repository' "$w/conflicting-origin.error"
grep -Fq 'GitHub origin changed during preflight' "$w/changed-origin.error"
# spec: scripts/lifecycle-preflight.sh -- scoped origin cases use the ordinary local and adapter entry points.
if [ "${SHIPYARD_TEST_LIFECYCLE_ORIGIN_ONLY:-no}" = yes ];then
 printf 'PASS: lifecycle-preflight origin scope\n'
 exit 0
fi
cp "$w/proposal" "$w/proposal-base";cp "$w/observed" "$w/observed-base"
recount() {
 awk -F '\t' 'BEGIN{OFS="\t"} $1!="end" {print;n++} END{print "end",n-1}' "$1" > "$w/recount"
 mv "$w/recount" "$1"
}
run() {
 name=$1;want=$2;keep_time=${3:-no}
 if [ "$keep_time" != yes ];then
  awk -F '\t' -v epoch="$(date +%s)" 'BEGIN{OFS="\t"} $1=="identity" && $2=="sampled-at" {$3=epoch} {print}' "$w/observed" > "$w/refreshed"
  mv "$w/refreshed" "$w/observed"
 fi
 rc=0
 sh "$here/scripts/lifecycle-preflight.sh" --operation "${operation:-push}" --root "$r" --observed "$w/observed" --proposal "$w/proposal" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] && [ ! -s "$w/out" ] || { echo "FAIL: $name returned $rc, want $want";cat "$w/out" "$w/error" "$w/observed" "$w/$name.report";exit 1; }
 if [ -e "$w/$name.report" ];then
  sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
  awk -F '\t' '$1=="identity" && $2=="execution-authority" && $3=="none" {n++} END{exit n!=1}' "$w/$name.report" || { echo 'FAIL: lifecycle report claimed authority';exit 1; }
 fi
}
reset() { cp "$w/proposal-base" "$w/proposal";cp "$w/observed-base" "$w/observed";operation=push; }
reset
printf 'identity\tapproved\tyes\n' >> "$w/proposal";recount "$w/proposal"
run forged-approval 2
[ ! -e "$w/forged-approval.report" ] || { echo 'FAIL: unknown approval field was accepted';exit 1; }
reset
awk -F '\t' '$1!="coverage" || $2!="issues"' "$w/observed" > "$w/cut";mv "$w/cut" "$w/observed";recount "$w/observed"
run missing-collection 2
reset
awk -F '\t' 'BEGIN{OFS="\t"} $1=="coverage" && $2=="issues" {$3="denied"} {print}' "$w/observed" > "$w/denied";mv "$w/denied" "$w/observed"
run denied-collection 2
[ -f "$w/denied-collection.report" ] || { echo 'FAIL: denied collection was malformed rather than reported';exit 1; }
awk -F '\t' '$1=="result" && $2=="open-work-inspected" && $3=="pass" {bad=1} END{exit bad}' "$w/denied-collection.report" || { echo 'FAIL: unread open work was reported empty';cat "$w/denied-collection.report";exit 1; }
reset
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="repository-id" {$3=43} {print}' "$w/observed" > "$w/wrong";mv "$w/wrong" "$w/observed"
run wrong-repository-id 2
reset
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="sampled-at" {$3=1} {print}' "$w/observed" > "$w/old";mv "$w/old" "$w/observed"
run stale-observation 2 yes
reset
printf 'pull\t7\talice\tContributor%%09work\thttps://github.com/Mavergreen/widget/pull/7\t%s\trefs/heads/main\n' "$revision" >> "$w/observed";recount "$w/observed"
run contributor-work 2
grep -q 'https://github.com/Mavergreen/widget/pull/7' "$w/contributor-work.report" || { echo 'FAIL: contributor item omitted';exit 1; }
reset
printf 'issue\t1\trenovate[bot]\tDependency Dashboard\thttps://github.com/Mavergreen/widget/issues/1\n' >> "$w/observed";recount "$w/observed"
run dashboard-excluded 0
reset
printf 'run\t19\tin_progress\tpush\trefs/heads/main\t%s\t.github/workflows/release.yml\n' "$revision" >> "$w/observed";recount "$w/observed"
run main-queue-reported 0
grep -q 'https://github.com/Mavergreen/widget/actions/runs/19' "$w/main-queue-reported.report" || { echo 'FAIL: active run omitted';exit 1; }
awk -F '\t' '$1=="result" && $2=="run-queue-inspected" && $3=="pass" && $5~/contains 1 active main-associated run/ {n++} END{exit n!=1}' "$w/main-queue-reported.report"
operation=release
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="operation" {$3="release"} $1=="identity" && $2=="mutation-scope" {$3="release-publish"} {print}' "$w/proposal" > "$w/release";mv "$w/release" "$w/proposal"
run conflicting-release 2
[ -f "$w/conflicting-release.report" ] || { echo 'FAIL: release conflict was malformed rather than reported';exit 1; }
awk -F '\t' 'BEGIN{OFS="\t"} $1=="run" {$4="workflow_dispatch";$5="refs/heads/topic"} {print}' "$w/observed" > "$w/topic";mv "$w/topic" "$w/observed"
# spec: scripts/lifecycle-preflight.sh -- Keep the remote target observation bound to main; the active run is on a branch.
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="ref" {$3="refs/heads/main"} {print}' "$w/observed" > "$w/main";mv "$w/main" "$w/observed"
run branch-dispatch-conflict 2
reset
printf 'pull\t8\trenovate[bot]\tDependency Dashboard\thttps://github.com/Mavergreen/widget/pull/8\t%s\trefs/heads/main\n' "$revision" >> "$w/observed";recount "$w/observed"
run renovate-pull-not-excluded 2
awk -F '\t' '$1=="result" && $2=="open-work-inspected" && $3=="blocked" && $4=="https://github.com/Mavergreen/widget/pull/8" && $5~/renovate/ {n++} END{exit n!=1}' "$w/renovate-pull-not-excluded.report" ||
 { echo 'FAIL: Renovate pull request omitted from the open-work review';exit 1; }

reset
printf 'issue\t2\talice\tDependency Dashboard\thttps://github.com/Mavergreen/widget/issues/2\n' >> "$w/observed";recount "$w/observed"
run human-dashboard-not-excluded 2
reset
awk -F '\t' 'BEGIN{OFS="\t"} $1=="coverage" && $2=="runs" {$3="denied"} {print}' "$w/observed" > "$w/no-runs";mv "$w/no-runs" "$w/observed"
run unread-run-queue 2
awk -F '\t' '$1=="result" && $2=="run-queue-inspected" && $3=="pass" {bad=1} END{exit bad}' "$w/unread-run-queue.report" || { echo 'FAIL: unread run queue was reported clean';exit 1; }
reset
awk -F '\t' -v epoch="$(($(date +%s)+3600))" 'BEGIN{OFS="\t"} $1=="identity" && $2=="sampled-at" {$3=epoch} {print}' "$w/observed" > "$w/future";mv "$w/future" "$w/observed"
run future-observation 2 yes
reset
awk -F '\t' '$1!="end"' "$w/observed" > "$w/truncated";mv "$w/truncated" "$w/observed"
run truncated-observation 2
reset
printf '\000' >> "$w/proposal"
run nul-proposal 2
reset
operation=release
run wrong-operation 2
reset
before=$(shasum -a 256 < "$w/report")
rc=0;sh "$here/scripts/lifecycle-preflight.sh" --operation push --root "$r" --observed "$w/observed" --proposal "$w/proposal" --out "$w/report" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ "$(shasum -a 256 < "$w/report")" = "$before" ] || { echo 'FAIL: existing report was overwritten';exit 1; }
# spec: scripts/lifecycle-preflight.sh -- An empty commit changes the approved revision without changing snapshot bytes.
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -qm next
next=$(git -C "$r" rev-parse HEAD)
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/same-source"
cmp -s "$w/source" "$w/same-source" || { echo 'FAIL: empty-commit control changed source bytes';exit 1; }
run stale-revision 2
awk -F '\t' -v revision="$next" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=revision} {print}' "$w/proposal" > "$w/next";mv "$w/next" "$w/proposal"
run fast-forward-proposal 0
awk -F '\t' '$1=="result" && $2=="history-fast-forward" && $3=="pass" {n++} END{exit n!=1}' "$w/fast-forward-proposal.report" || { echo 'FAIL: original fast-forward proof missing';exit 1; }
tree=$(git -C "$r" rev-parse HEAD^{tree})
orphan=$(printf 'unrelated\n' | git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit-tree "$tree")
awk -F '\t' -v base="$orphan" 'BEGIN{OFS="\t"} $1=="identity" && $2=="base-revision" {$3=base} {print}' "$w/proposal" > "$w/base";mv "$w/base" "$w/proposal"
awk -F '\t' -v base="$orphan" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=base} {print}' "$w/observed" > "$w/base";mv "$w/base" "$w/observed"
run unrelated-base 1
awk -F '\t' '$1=="result" && $2=="history-fast-forward" && $3=="fail" {n++} END{exit n!=1}' "$w/unrelated-base.report" || { echo 'FAIL: unrelated base was not rejected';exit 1; }
# spec: scripts/lifecycle-preflight.sh -- A clean status must not hide source edits from the proposed immutable commit.
reset
git -C "$r" update-index --assume-unchanged INGREDIENTS.md
printf 'uncommitted hidden edit\n' > "$r/INGREDIENTS.md"
[ -z "$(git -C "$r" status --porcelain)" ] || { echo 'FAIL: assume-unchanged control did not hide the edit';exit 1; }
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/hidden-source"
shasum -a 256 < "$w/hidden-source" > "$w/hash";read -r hidden rest < "$w/hash"
awk -F '\t' -v revision="$next" -v snapshot="$hidden" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=revision} $1=="identity" && $2=="snapshot-sha256" {$3=snapshot} {print}' "$w/proposal" > "$w/hidden";mv "$w/hidden" "$w/proposal"
run hidden-uncommitted-source 2
# spec: scripts/lifecycle-preflight.sh -- API head_branch labels remain distinct from an execution ref.
git -C "$r" update-index --no-assume-unchanged INGREDIENTS.md
printf 'ingredients\n' > "$r/INGREDIENTS.md"
reset
awk -F '\t' -v revision="$next" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=revision} {print}' "$w/proposal" > "$w/next";mv "$w/next" "$w/proposal"
printf 'run-head\t29\tin_progress\tworkflow_dispatch\tmain\t%s\t.github/workflows/release.yml\n' "$revision" >> "$w/observed";recount "$w/observed"
run api-head-association 0
grep -q 'API head_branch' "$w/api-head-association.report" || { echo 'FAIL: API head metadata was treated as execution context';exit 1; }
awk -F '\t' 'BEGIN{OFS="\t"} $1=="run-head" {$5="topic/%25branch+"} {print}' "$w/observed" > "$w/raw-head";mv "$w/raw-head" "$w/observed"
run api-head-encoded 0
grep -q 'API head_branch=topic/%25branch+' "$w/api-head-encoded.report" || { echo 'FAIL: head branch bytes changed';exit 1; }
printf 'run\t29\tin_progress\tworkflow_dispatch\trefs/heads/main\t%s\t.github/workflows/release.yml\n' "$revision" >> "$w/observed";recount "$w/observed"
run duplicate-run-kind 2
# spec: scripts/check-readme-reviewed.sh -- release history, never arbitrary tags, selects the first-release marker check.
reset
awk -F '\t' -v revision="$next" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=revision} $1=="identity" && $2=="operation" {$3="release"} $1=="identity" && $2=="mutation-scope" {$3="release-publish"} {print}' "$w/proposal" > "$w/release-proposal";mv "$w/release-proposal" "$w/proposal"
operation=release
run release-history-unreadable 2
awk -F '\t' '$1=="result" && $2=="first-readme-reviewed" && $3=="blocked" {n++} END{exit n!=1}' "$w/release-history-unreadable.report" || { echo 'FAIL: missing release history did not block first README review';exit 1; }
printf 'coverage\treleases\tcomplete\n' >> "$w/observed";recount "$w/observed"
run first-release-missing-readme 1
cp "$w/observed" "$w/no-releases"
printf 'release\t7\n' >> "$w/observed";recount "$w/observed"
run existing-release-no-readme 0
grep -q 'result.*first-readme-reviewed.*not-applicable' "$w/existing-release-no-readme.report" || exit 1
printf 'release\t7\n' >> "$w/observed";recount "$w/observed"
run duplicate-release-id 2
[ ! -e "$w/duplicate-release-id.report" ] || { echo 'FAIL: duplicate release history produced readiness';exit 1; }
cp "$w/no-releases" "$w/observed"
release_source() {
 git -C "$r" add -A
 git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "$1"
 new_head=$(git -C "$r" rev-parse HEAD)
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source-$1"
 shasum -a 256 < "$w/source-$1" > "$w/hash";read -r digest rest < "$w/hash"
 awk -F '\t' -v revision="$new_head" -v snapshot="$digest" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=revision} $1=="identity" && $2=="snapshot-sha256" {$3=snapshot} {print}' "$w/proposal" > "$w/revised-proposal";mv "$w/revised-proposal" "$w/proposal"
}
printf '# Widget\n\n**This README has not been read or edited by a human yet.**\n' > "$r/README.md"
release_source generated-readme
git -C "$r" -c tag.gpgsign=false tag unrelated-backup
run first-release-marker-even-with-tag 1
printf '# Widget\n\nReviewed fixture description.\n' > "$r/README.md"
release_source reviewed-readme
run first-release-reviewed-readme 0
mv "$r/README.md" "$r/README.real";ln -s README.real "$r/README.md"
release_source linked-readme
run first-release-linked-readme 2
grep -q 'result.*first-readme-reviewed.*blocked' "$w/first-release-linked-readme.report" || exit 1
printf 'release\t8\n' >> "$w/observed";recount "$w/observed"
run existing-release-linked-readme 0
awk -F '\t' 'BEGIN{OFS="\t"} $1=="coverage" && $2=="releases" {$3="denied"} {print}' "$w/observed" > "$w/partial-releases";mv "$w/partial-releases" "$w/observed"
run partial-release-records 2
[ ! -e "$w/partial-release-records.report" ] || { echo 'FAIL: incomplete release items produced readiness';exit 1; }
# spec: scripts/lifecycle-preflight.sh -- even an ancestral main update fails when it adds a merge commit.
reset
merge_tree=$(git -C "$r" rev-parse HEAD^{tree})
side=$(printf 'side\n' | git -C "$r" -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit-tree "$merge_tree" -p "$revision")
merge=$(printf 'merge\n' | git -C "$r" -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit-tree "$merge_tree" -p "$next" -p "$side")
git -C "$r" -c core.hooksPath=/dev/null checkout --quiet --detach "$merge"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/merged-source"
shasum -a 256 < "$w/merged-source" > "$w/hash";read -r merged_source rest < "$w/hash"
awk -F '\t' -v head="$merge" -v digest="$merged_source" 'BEGIN{OFS="\t"} $1=="identity" && $2=="revision" {$3=head} $1=="identity" && $2=="snapshot-sha256" {$3=digest} {print}' "$w/proposal" > "$w/merged-proposal"
mv "$w/merged-proposal" "$w/proposal"
run merge-on-main 1
awk -F '\t' '$1=="result" && $2=="history-fast-forward" && $3=="fail" && $5~/adds a merge commit/ {n++} END{exit n!=1}' "$w/merge-on-main.report"
# spec: scripts/lifecycle-preflight.sh -- a source-bound main workflow update requires a complete, inactive run observation.
reset
git -C "$r" -c core.hooksPath=/dev/null checkout --quiet --detach "$next"
mkdir -p "$r/.github/workflows"
cp "$here/.github/workflows/ci.yml" "$r/.github/workflows/ci.yml"
git -C "$r" add .github/workflows/ci.yml
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm workflow
workflow_revision=$(git -C "$r" rev-parse HEAD)
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/workflow-source"
shasum -a 256 < "$w/workflow-source" > "$w/hash";read -r workflow_snapshot rest < "$w/hash"
awk -F '\t' -v head="$workflow_revision" -v digest="$workflow_snapshot" '
 BEGIN{OFS="\t"}
 $1=="identity" && $2=="revision" {$3=head}
 $1=="identity" && $2=="snapshot-sha256" {$3=digest}
 {print}
' "$w/proposal" > "$w/workflow-proposal"
mv "$w/workflow-proposal" "$w/proposal"
workflow_result() {
 awk -F '\t' -v want="$2" '$1=="result" && $2=="workflow-no-inflight-change" && $3==want {n++} END{exit n!=1}' "$w/$1.report" ||
  { echo "FAIL: missing workflow update verdict $2 in $1";exit 1; }
}
# spec: scripts/policy/explain/branch-before-ci-only.md -- exact workflow edits get a read-only branch proposal.
branch_result() {
 awk -F '\t' -v want="$2" -v proposed_ref="refs/heads/shipyard-ci-$workflow_revision" '
  $1=="result" && $2=="branch-before-ci-only" && $4==".github/workflows/ci.yml" {
   n++;if($3==want && index($6,proposed_ref))matched++
  }
  END{exit !(n==1 && matched==1)}
 ' "$w/$1.report" || { echo "FAIL: exact branch proposal $2 missing in $1";exit 1; }
}
run empty-workflow-queue 0
workflow_result empty-workflow-queue pass
branch_result empty-workflow-queue pass
sh "$here/scripts/policy/remote.sh" lifecycle-plan --root "$r" --operation push --repo Mavergreen/widget \
 --repository-id 42 --ref refs/heads/main < "$w/observed" > "$w/remote-workflow.report"
sh "$here/scripts/policy/format.sh" validate "$w/remote-workflow.report"
branch_result remote-workflow pass
printf 'run-head\t29\tqueued\tworkflow_dispatch\ttopic\t%s\t.github/workflows/release.yml\n' "$revision" >> "$w/observed";recount "$w/observed"
run unclassified-active-workflow 2
workflow_result unclassified-active-workflow blocked
branch_result unclassified-active-workflow blocked
grep -q 'https://github.com/Mavergreen/widget/actions/runs/29' "$w/unclassified-active-workflow.report"
cp "$w/observed-base" "$w/observed"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="coverage" && $2=="runs" {$3="denied"} {print}' "$w/observed" > "$w/denied-queue"
mv "$w/denied-queue" "$w/observed"
run unobserved-workflow-queue 2
workflow_result unobserved-workflow-queue blocked
branch_result unobserved-workflow-queue blocked
cp "$w/observed-base" "$w/observed"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="sampled-at" {$3=1} {print}' "$w/observed" > "$w/stale-queue"
mv "$w/stale-queue" "$w/observed"
run stale-workflow-queue 2 yes
[ ! -e "$w/stale-workflow-queue.report" ] || { echo 'FAIL: stale queue produced a CI branch proposal';exit 1; }
cp "$w/observed-base" "$w/observed"
awk -F '\t' '$1!="coverage" || $2!="runs"' "$w/observed" > "$w/missing-queue"
mv "$w/missing-queue" "$w/observed"
recount "$w/observed"
run missing-workflow-queue 2
[ ! -e "$w/missing-workflow-queue.report" ] || { echo 'FAIL: missing queue produced a CI branch proposal';exit 1; }
workflow_result main-queue-reported not-applicable
# spec: scripts/policy/explain/publish-predicted.md -- the counter auto-cut proposal uses the actual checked shipping decision.
r=$w/counter-auto-cut
policy_fixture "$r"
git -C "$r" remote add origin https://github.com/Mavergreen/shipyard.git
mkdir -p "$r/scripts" "$r/.github/workflows"
cp "$here/MavericksShipyardConfig.cmake" "$r/"
for helper in release-version.sh check-release-version.sh versioning.sh lib.sh lib/vercmp.sh deviations.sh policy/rules/versioning.sh policy/rules/check-release-version.sh;do
 mkdir -p "$r/scripts/$(dirname "$helper")"
 cp "$here/scripts/$helper" "$r/scripts/$helper"
done
printf '# Ingredients\n\n## Versioning\n\n- counter\n' > "$r/INGREDIENTS.md"
printf '1.0\n' > "$r/UPSTREAM_VERSION"
cat > "$r/.github/workflows/release.yml" <<'YAML'
on:
  push:
    branches: [main]
jobs:
  version-check:
    runs-on: ubuntu-latest
    outputs:
      tag: ${{ steps.ver.outputs.tag }}
      publishing: ${{ steps.ver.outputs.publishing }}
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - id: ver
        run: |
          set -eu
          t="$(sh scripts/release-version.sh --product shipyard)"
          p="$(sh scripts/check-release-version.sh --shipping --product shipyard --sha "$GITHUB_SHA")"
          sh scripts/check-release-version.sh --product shipyard --version "$t" --sha "$GITHUB_SHA" --publishing "$p"
          echo "tag=$t" >> "$GITHUB_OUTPUT"
          echo "publishing=$p" >> "$GITHUB_OUTPUT"
  publish:
    needs: version-check
    if: needs.version-check.outputs.publishing == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: ${{ needs.version-check.outputs.tag }}
      product: shipyard
YAML
publication_commit() {
 git -C "$r" add -A
 git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "$1"
}
publication_commit 'published baseline'
publication_base=$(git -C "$r" rev-parse HEAD)
git -C "$r" -c tag.gpgsign=false tag v1.0.40
publication_repository=Mavergreen/shipyard
publication_plan() {
 publication_head=$(git -C "$r" rev-parse HEAD)
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source-$1"
 shasum -a 256 < "$w/source-$1" > "$w/hash";read -r publication_snapshot rest < "$w/hash"
 printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\tpush\nidentity\trepository\t%s\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\nidentity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\tgit-push\nend\t8\n' \
  "$publication_repository" "$publication_base" "$publication_head" "$publication_snapshot" > "$w/proposal"
 printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\t%s\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\ncoverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\nend\t8\n' \
  "$publication_repository" "$publication_base" "$(date +%s)" > "$w/observed"
 run "$1" "$2"
}
printf 'Documentation only.\n' > "$r/README.md"
publication_commit docs
publication_plan docs-only-counter 0
grep -qF 'counter shipping decision is no' "$w/docs-only-counter.report" || { echo 'FAIL: documentation-only counter prediction missing';exit 1; }
# spec: scripts/release-plan.sh -- the same committed workflow predicts the counter plan without inventing a declared-state marker.
counter_release_plan() {
 plan_name=$1;expected_status=$2;context_repo=$3
 cat > "$w/counter-context" <<EOF
schema	shipyard-release-context/v1
identity	product	shipyard
identity	repository	$context_repo
identity	model	auto-cut
identity	event	push
identity	ref	refs/heads/main
identity	local-release	false
identity	reconcile	false
identity	package	true
identity	modern-smoke	true
identity	releases-complete	false
end	10
EOF
 actual_status=0
 sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/counter-context" --out "$w/$plan_name.plan" > "$w/$plan_name.stdout" 2> "$w/$plan_name.stderr" || actual_status=$?
 [ "$actual_status" = "$expected_status" ] || {
  printf 'FAIL: %s expected status %s, got %s\n' "$plan_name" "$expected_status" "$actual_status"
  cat "$w/$plan_name.stderr";exit 1
 }
 [ ! -s "$w/$plan_name.stdout" ]
 if [ "$expected_status" != 0 ];then [ ! -e "$w/$plan_name.plan" ];fi
}
counter_release_plan counter-plan-docs 0 Mavergreen/shipyard
grep -qFx "$(printf 'identity\treason\tcounter-nonshipping')" "$w/counter-plan-docs.plan"
printf 'Runtime input.\n' > "$r/shipping-input"
publication_commit shipping-change
publication_plan changed-counter 0
grep -qF 'counter shipping decision is yes' "$w/changed-counter.report" || { echo 'FAIL: shipping counter prediction missing';exit 1; }
counter_release_plan counter-plan-shipping 0 Mavergreen/shipyard
awk -F '\t' '
 $1=="identity" && $2=="reason" && $3=="counter-shipping" {reason++}
 $1=="identity" && $2=="version" && $3=="1.0.41" {version++}
 $1=="identity" && $2=="state" && $3=="-" {state++}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="stage" && $2=="state" && $3=="skipped" {skip++}
 $1=="stage" && $2=="sign" && $3=="required" && $4=="artifact" {sign++}
 $1=="stage" && $2=="scan" && $3=="required" && $5=="after-attempt" {scan++}
 $1=="stage" && $2=="final-artifacts" && $3=="required" && $4=="sign,notes" {final++}
 END{exit !(reason==1 && version==1 && state==1 && authority==1 && skip==1 && sign==1 && scan==1 && final==1)}
' "$w/counter-plan-shipping.plan"
counter_release_plan other-counter-repository 2 Mavergreen/other
git -C "$r" remote set-url origin https://github.com/Mavergreen/other.git
counter_release_plan other-counter-origin 2 Mavergreen/shipyard
grep -qF 'GitHub origin does not match the planned repository' "$w/other-counter-origin.stderr"
git -C "$r" remote set-url origin https://github.com/Mavergreen/shipyard.git
printf 'Dirty runtime input.\n' > "$r/shipping-input"
counter_release_plan dirty-counter-source 2 Mavergreen/shipyard
grep -qF 'counter source must match the committed checkout' "$w/dirty-counter-source.stderr"
printf 'Runtime input.\n' > "$r/shipping-input"
cp "$r/scripts/policy/rules/check-release-version.sh" "$w/source-shipping-helper"
printf '#!/bin/sh\nprintf "yes\\n"\n' > "$r/scripts/policy/rules/check-release-version.sh"
publication_commit changed-shipping-helper
publication_plan unsupported-counter-helper 2
awk -F '\t' '$1=="result" && $2=="publish-predicted" && $3=="blocked" {n++} END{exit n!=1}' "$w/unsupported-counter-helper.report"
cp "$w/source-shipping-helper" "$r/scripts/policy/rules/check-release-version.sh"
sed 's/--publishing "$p"/--publishing yes/' "$r/.github/workflows/release.yml" > "$w/edited-auto-cut"
cp "$w/edited-auto-cut" "$r/.github/workflows/release.yml"
publication_commit edited-workflow
publication_plan unsupported-counter-workflow 2
awk -F '\t' '$1=="result" && $2=="publish-predicted" && $3=="blocked" {n++} END{exit n!=1}' "$w/unsupported-counter-workflow.report"
# spec: scripts/policy/explain/publish-predicted.md -- the known direct port route needs no invented declared-state digest.
r=$w/direct-port-auto-cut
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
cp "$here/tests/fixtures/policy/workflows/1password--release.workflow" "$r/.github/workflows/release.yml"
git -C "$r" remote add origin https://github.com/Mavergreen/1password.git
printf '# Ingredients\n\n## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
printf '1.2\n' > "$r/UPSTREAM_VERSION"
publication_commit 'published port baseline'
publication_base=$(git -C "$r" rev-parse HEAD)
git -C "$r" -c tag.gpgsign=false tag 1.2-mavericks.1
publication_repository=Mavergreen/1password
printf 'Packaging feedback.\n' > "$r/README.md"
publication_commit already-published
publication_plan existing-port-release 0
grep -qF 'port decision is no for 1.2-mavericks.1' "$w/existing-port-release.report" ||
 { echo 'FAIL: already minted port decision missing';exit 1; }
printf '1.3\n' > "$r/UPSTREAM_VERSION"
publication_commit new-upstream
publication_plan unminted-port-release 0
grep -qF 'port decision is yes for 1.3-mavericks.1' "$w/unminted-port-release.report" ||
 { echo 'FAIL: unminted port decision missing';exit 1; }
git -C "$r" remote set-url origin https://github.com/Mavergreen/other.git
publication_plan wrong-port-origin 2
[ ! -e "$w/wrong-port-origin.report" ] || { echo 'FAIL: mismatched origin reached publication prediction';exit 1; }
grep -Fq 'GitHub origin does not match the planned repository' "$w/error"
# spec: scripts/policy/explain/publish-predicted.md -- an unrecognized conventional release route needs visible review.
git -C "$r" remote set-url origin https://github.com/Mavergreen/1password.git
cat > "$r/.github/workflows/release.yml" <<'YAML'
on:
  push:
    branches: [main]
jobs:
  private-release-recipe:
    runs-on: ubuntu-latest
    steps: [{run: sh ./product-release.sh}]
YAML
publication_commit unsupported-direct-recipe
publication_plan unsupported-direct-recipe 2
awk -F '\t' '
 $1=="result" && $2=="publish-predicted" && $3=="blocked" && $4==".github/workflows/release.yml" {n++}
 END{exit n!=1}' "$w/unsupported-direct-recipe.report"
# spec: scripts/policy/explain/transition-plan-current.md -- operation proposals must carry the checked exit state of declared transitions.
r=$w/transition-operation
policy_fixture "$r"
publication_commit baseline
publication_base=$(git -C "$r" rev-parse HEAD)
publication_repository=Mavergreen/widget
printf 'Temporary product implementation.\n' > "$r/delegate.txt"
shasum -a 256 < "$r/delegate.txt" > "$w/hash";read -r reviewed_digest rest < "$w/hash"
printf 'adopt-shared\tdelegate.txt\t%s\n' "$reviewed_digest" > "$r/transition-decisions.tsv"
publication_commit missing-transition-exit
publication_plan missing-transition-exit 1
grep -qF 'temporary decision adopt-shared has no exit task' "$w/missing-transition-exit.report"
printf 'adopt-shared\tdelegate.txt\t%s\ttracked-path\tshared.txt\tadopt-shared-implementation\n' "$reviewed_digest" > "$r/transition-exits.tsv"
publication_commit pending-transition-exit
publication_plan pending-transition-exit 0
awk -F '\t' '$1=="result" && $2=="transition-plan-current" && $3=="pass" {n++} END{exit n!=1}' "$w/pending-transition-exit.report"
printf 'Shared replacement.\n' > "$r/shared.txt"
publication_commit due-transition-exit
publication_plan due-transition-exit 1
grep -qF 'transition trigger is present in tracked source for adopt-shared' "$w/due-transition-exit.report"
remote_status=0
sh "$here/scripts/policy/remote.sh" lifecycle-plan --root "$r" --operation push --repo Mavergreen/widget --repository-id 42 --ref refs/heads/main < "$w/observed" > "$w/remote-due-transition" || remote_status=$?
[ "$remote_status" = 1 ]
cmp "$w/due-transition-exit.report" "$w/remote-due-transition"
# spec: scripts/policy/explain/transition-plan-current.md -- compatibility decisions and exit-only records also require bound checks.
r=$w/compatibility-transition-operation
policy_fixture "$r"
publication_commit baseline
publication_base=$(git -C "$r" rev-parse HEAD)
publication_repository=Mavergreen/widget
mkdir "$r/patches"
printf 'Temporary fallback.\n' > "$r/patches/local.patch"
printf 'Scoped review.\n' > "$r/review.txt"
shasum -a 256 < "$r/patches/local.patch" > "$w/hash";read -r reviewed_digest rest < "$w/hash"
printf 'restore-shared\tpatches/local.patch\t%s\tpublished-release\tMavergreen/recaulk@v1.2.3\tremove-local-patch\n' \
  "$reviewed_digest" > "$w/compatibility-exit"
cp "$w/compatibility-exit" "$r/transition-exits.tsv"
publication_commit orphan-compatibility-exit
publication_plan orphan-compatibility-exit 1
grep -qF 'plan task has no matching temporary decision' "$w/orphan-compatibility-exit.report"
rm "$r/transition-exits.tsv"
printf 'patches/local.patch\t%s\ttemporary-local\tFallback needed\treview.txt\tWait for shared support\tRecaulk\trestore-shared\n' \
  "$reviewed_digest" > "$r/compatibility-decisions.tsv"
publication_commit missing-compatibility-exit
publication_plan missing-compatibility-exit 1
grep -qF 'temporary decision restore-shared has no exit task' "$w/missing-compatibility-exit.report"
cp "$w/compatibility-exit" "$r/transition-exits.tsv"
publication_commit valid-compatibility-exit
publication_plan valid-compatibility-exit 0
awk -F '\t' '$1=="result" && $2=="transition-plan-current" && $3=="pass" {n++} END{exit n!=1}' "$w/valid-compatibility-exit.report"
printf 'Fallback changed after review.\n' >> "$r/patches/local.patch"
publication_commit stale-compatibility-exit
publication_plan stale-compatibility-exit 1
grep -qF 'plan restore-shared no longer matches the accepted source bytes' "$w/stale-compatibility-exit.report"
printf 'PASS: lifecycle-preflight\n'
