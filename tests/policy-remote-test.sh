#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/remote.sh -- wrong metadata is drift, unreadable metadata is blocked, and secret metadata never becomes runtime validity or key generation.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-remote.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/remote.sh
version=$(sh "$S" version)
revision=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
source=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
input() {
 rule=$1;cap=$2;desired=$3;status=$4;value=$5
 case "$cap" in
  github-actions-policy)locator=/repos/Mavergreen/demo/actions/permissions/workflow;;
  github-secret-eligibility)
   case "$status" in
    missing)locator=/orgs/Mavergreen/actions/secrets;;
    *)locator=secret-metadata:Mavergreen/demo/SPARKLE_PRIVATE_KEY;;
   esac;;
  github-topics)locator=/repos/Mavergreen/demo/topics;;
  *)locator=/repos/Mavergreen/demo;;
 esac
 locator=${6:-$locator}
 { printf 'schema\tshipyard-remote/v1\nidentity\tkind\tobservations\nidentity\tpolicy-version\t%s\nidentity\trepository\tMavergreen/demo\nidentity\tsource-revision\t%s\nidentity\tsource-sha256\t%s\n' "$version" "$revision" "$source"
 printf 'desired\t%s\tMavergreen/demo\t%s\t%s\trepository\t%s\n' "$rule" "$cap" "$desired" "$revision"
 printf 'observation\t%s\tMavergreen/demo\toperator\t%s\t%s\t%s\t2026-12-02T00:00:00Z\nend\t7\n' "$rule" "$status" "$value" "$locator"; } > "$w/input"
}
run() {
 want=$1;rc=0
 sh "$S" evaluate < "$w/input" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: remote exit $rc expected $want";cat "$w/error";cat "$w/report";exit 1; }
}
# spec: scripts/policy/remote-input.awk -- a retained observation needs a real UTC date, without a freshness requirement.
input github-automerge github-automerge true observed true
run 0
cp "$w/input" "$w/dated-input"
cp "$w/report" "$w/dated-report"
sed 's/2026-12-02T00:00:00Z/2000-02-29T00:00:00Z/' "$w/dated-input" > "$w/input"
run 0
cmp -s "$w/dated-report" "$w/report" || { echo 'FAIL: historical observation changed the evaluation output';exit 1; }
sed 's/2026-12-02T00:00:00Z/1900-02-29T00:00:00Z/' "$w/dated-input" > "$w/input"
rc=0;sh "$S" evaluate < "$w/input" > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/report" ] || { echo "FAIL: raw observation accepted impossible UTC date (exit $rc)";exit 1; }
grep -Fq 'invalid observation' "$w/error"
input github-automerge github-automerge true observed false
run 1
awk -F '\t' '$1=="result" && $3=="fail" {drift=1} $1=="intent" && $4=="api" && $5=="set-repository-automerge" {intent=1} $1=="end" {end=1} END {exit !(drift && intent && end)}' "$w/report"
original_intent=$(awk -F '\t' '$1=="intent" {print $7}' "$w/report")
sed 's/2026-12-02T00:00:00Z/2026-12-02T00:00:01Z/' "$w/input" > "$w/later";cp "$w/later" "$w/input"
run 1
later_intent=$(awk -F '\t' '$1=="intent" {print $7}' "$w/report")
[ "$original_intent" = "$later_intent" ] || { echo 'FAIL: unchanged freshly observed state invalidated repair binding';exit 1; }
sed 's/operator/another-principal/' "$w/input" > "$w/other";cp "$w/other" "$w/input"
run 1
other_intent=$(awk -F '\t' '$1=="intent" {print $7}' "$w/report")
[ "$original_intent" != "$other_intent" ] || { echo 'FAIL: principal change retained repair binding';exit 1; }
input github-actions-policy github-actions-policy read-no-approve observed write-approve
run 1
awk -F '\t' '$1=="intent" && $5=="set-actions-policy" {ok=1} END{exit !ok}' "$w/report"
input github-actions-policy github-actions-policy read-no-approve observed read-no-approve
run 0
# spec: scripts/policy/remote.sh -- repository settings need the exact endpoint and repository from the observed scope.
mismatched=
reject_mismatched_setting() {
  label=$1;rc=0
  sh "$S" evaluate < "$w/input" > "$w/report" 2> "$w/error" || rc=$?
  if [ "$rc" != 2 ] || grep -q '^intent[[:space:]]' "$w/report";then
   mismatched="$mismatched $label=$rc"
  elif [ "$label" = automerge-unbound-subject ];then
   [ ! -s "$w/report" ] || { echo 'FAIL: wrong repository subject published a receipt';exit 1; }
  else
   awk -F '\t' '$1=="result" && $3=="blocked" && $5=="" {n++} END{exit n!=1}' "$w/report" ||
    { echo "FAIL: $label did not publish a scoped blocked result";exit 1; }
  fi
}
input github-automerge github-automerge true observed true /repos/Mavergreen/other
reject_mismatched_setting automerge-other-repository
input github-actions-policy github-actions-policy read-no-approve observed read-no-approve /repos/Mavergreen/demo
reject_mismatched_setting actions-unrelated-endpoint
input github-actions-policy github-actions-policy read-no-approve observed write-approve /repos/Mavergreen/other/actions/permissions/workflow
reject_mismatched_setting actions-unbound-intent
input github-automerge github-automerge true missing - /repos/Mavergreen/other
reject_mismatched_setting automerge-unbound-missing
input github-automerge github-automerge true observed true /repos/Mavergreen/other
awk -F '\t' 'BEGIN{OFS=FS} $1=="desired" || $1=="observation" {$3="Mavergreen/other"} {print}' "$w/input" > "$w/wrong-subject"
cp "$w/wrong-subject" "$w/input"
reject_mismatched_setting automerge-unbound-subject
[ -z "$mismatched" ] || { echo "FAIL: accepted unbound repository settings:$mismatched";exit 1; }
# spec: scripts/policy/remote.sh -- eligibility cannot consume a different repository or inventory endpoint.
secret_eligible='{"name":"SPARKLE_PRIVATE_KEY","visibility":"selected","repository_id":123,"repository_private":false,"selected_repository":true,"repository_shadow":false}'
secret_unselected='{"name":"SPARKLE_PRIVATE_KEY","visibility":"selected","repository_id":123,"repository_private":false,"selected_repository":false,"repository_shadow":false}'
mismatched=
reject_mismatched_secret() {
 label=$1;rc=0
 sh "$S" evaluate < "$w/input" > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != 2 ] || grep -q '^intent[[:space:]]' "$w/report";then
  mismatched="$mismatched $label=$rc"
 elif [ "$label" = foreign-secret-subject ];then
  [ ! -s "$w/report" ] || { echo 'FAIL: foreign secret subject published a receipt';exit 1; }
 else
  awk -F '\t' '$1=="result" && $3=="blocked" && $5=="" {n++} END{exit n!=1}' "$w/report" ||
   { echo "FAIL: $label did not publish a scoped blocked result";exit 1; }
 fi
}
input github-secret-eligibility github-secret-eligibility organization observed "$secret_eligible" secret-metadata:Mavergreen/other/SPARKLE_PRIVATE_KEY
reject_mismatched_secret other-repo-eligibility
input github-secret-eligibility github-secret-eligibility organization observed "$secret_unselected" /orgs/Mavergreen/actions/secrets
reject_mismatched_secret unbound-grant
input github-secret-eligibility github-secret-eligibility organization missing - /orgs/Other/actions/secrets
reject_mismatched_secret unrelated-org-missing
input github-secret-eligibility github-secret-eligibility organization missing - /repos/Mavergreen/demo/actions/secrets
reject_mismatched_secret unrelated-endpoint-missing
input github-secret-eligibility github-secret-eligibility organization observed "$secret_eligible" secret-metadata:Mavergreen/other/SPARKLE_PRIVATE_KEY
awk -F '\t' 'BEGIN{OFS=FS} $1=="desired" || $1=="observation" {$3="Mavergreen/other"} {print}' "$w/input" > "$w/wrong-subject"
cp "$w/wrong-subject" "$w/input"
reject_mismatched_secret foreign-secret-subject
[ -z "$mismatched" ] || { echo "FAIL: accepted unbound signing metadata:$mismatched";exit 1; }
input github-secret-eligibility github-secret-eligibility organization missing -
run 1
awk -F '\t' '$1=="intent" && $4=="interaction" && $5=="request-existing-signing-key" {ok=1} $1=="intent" && $5~/create|generate|rotate/ {bad=1} END {exit !(ok && !bad)}' "$w/report"
input github-secret-eligibility github-secret-eligibility organization observed "$secret_eligible"
run 0
input github-secret-eligibility github-secret-eligibility organization observed "$secret_unselected"
run 1
awk -F '\t' '$1=="intent" && $5=="grant-secret-repository" {ok=1} END{exit !ok}' "$w/report"
input github-secret-eligibility github-secret-eligibility organization observed '{"name":"SPARKLE_PRIVATE_KEY","visibility":"selected","repository_id":123,"repository_private":false,"selected_repository":true,"repository_shadow":true}'
run 1
[ "$(awk -F '\t' '$1=="intent" {n++} END{print n+0}' "$w/report")" = 0 ] || { echo 'FAIL: shadowed key generated replacement action';exit 1; }
input github-automerge github-automerge true unsupported-token -
run 2
if grep '^intent' "$w/report" >/dev/null;then echo 'FAIL: unsupported token produced mutation';exit 1;fi
input github-secret-eligibility github-secret-runtime valid observed configured
run 2
awk -F '\t' '$1=="result" && $3=="blocked" {ok=1} END {exit !ok}' "$w/report"
input github-automerge github-automerge true observed true
sed 's|Mavergreen/demo|Mavergreen/..|g' "$w/input" > "$w/bad-repository";cp "$w/bad-repository" "$w/input"
run 2
[ ! -s "$w/report" ] || { echo 'FAIL: invalid repository identity supplied a policy verdict';exit 1; }
input github-automerge unknown-capability true observed true
run 2
sed '$d' "$w/input" > "$w/partial";cp "$w/partial" "$w/input"
run 2
[ ! -s "$w/report" ] || { echo 'FAIL: truncated input published evaluation';exit 1; }
printf 'schema\tunknown/v99\nend\t0\n' > "$w/input"
run 2
[ ! -s "$w/report" ] || exit 1
# spec: scripts/policy/remote.sh -- invalid UTF-8 cannot cross the same protocol that Fleet validates strictly.
invalid=$(printf '\377')
input github-automerge github-automerge true observed "$invalid"
run 2
[ ! -s "$w/report" ] || { echo 'FAIL: invalid UTF-8 published evaluation';exit 1; }
# spec: scripts/repo-topics.sh -- topic vocabulary and advisory behavior belong to the existing shared helper.
input github-topics github-topics valid observed '["mavergreen","mavericks","macos","osx","retrocomputing","cli"]'
run 0
# spec: scripts/policy/remote-export.sh -- export observes a real checkout and binds the complete source snapshot.
. "$here/tests/lib/policy_fixture.sh"
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows"
printf 'on: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo test\n' > "$r/.github/workflows/ci.yml"
git -C "$r" add .;git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm fixture
rev=$(git -C "$r" rev-parse HEAD)
sh "$S" export --root "$r" --repo Mavergreen/demo --revision "$rev" > "$w/desired"
awk -F '\t' '$1=="identity" && $2=="kind" && $3=="desired" {kind=1} $1=="desired" && $4=="github-required-checks" {checks=1} $1=="end" {complete=1} END{exit !(kind && checks && complete)}' "$w/desired"
sh "$S" export --root "$r" --repo Mavergreen/demo --revision HEAD > "$w/current-desired"
cmp -s "$w/desired" "$w/current-desired" || { echo 'FAIL: current export did not bind actual HEAD';exit 1; }
rc=0;sh "$S" export --root "$r" --repo Mavergreen/demo --revision "$revision" > "$w/wrong" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/wrong" ] || { echo 'FAIL: wrong source revision exported';exit 1; }

# spec: scripts/policy/remote-export.sh -- repository configuration cannot be exported from a subtree that omits root workflows.
mkdir "$r/component"
printf 'component\n' > "$r/component/INGREDIENTS.md"
git -C "$r" add component/INGREDIENTS.md
rc=0
sh "$S" export --root "$r/component" --repo Mavergreen/demo --revision "$rev" > "$w/partial-root" 2> "$w/partial-error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/partial-root" ] || { echo "FAIL: partial checkout exported repository configuration (exit $rc)";exit 1; }

# spec: scripts/policy/workflow/applicable.sh -- the remote reader query consumes workflow bytes as data and shares trigger semantics.
printf 'on:\n  push:\n    branches-ignore: [main]\njobs: {}\n' | sh "$S" workflow-applicable --event push --ref refs/heads/main --default-ref refs/heads/main > "$w/applicable"
awk -F '\t' '$1=="applicable" && $2=="no" {ok=1} END{exit !ok}' "$w/applicable"
# spec: scripts/policy/code-digest.sh -- implementation identity includes code bytes and cannot silently omit linked code.
mkdir -p "$w/trusted"
cp -R "$here/scripts/." "$w/trusted/"
old_version=$(sh "$w/trusted/policy/remote.sh" version)
printf '\n# identity mutation\n' >> "$w/trusted/policy/workflow/expressions.awk"
new_version=$(sh "$w/trusted/policy/remote.sh" version)
[ "$old_version" != "$new_version" ] || { echo 'FAIL: changed policy code retained its identity';exit 1; }
printf '# external code\n' > "$w/outside.sh"
ln -s "$w/outside.sh" "$w/trusted/policy/workflow/linked.sh"
rc=0;sh "$w/trusted/policy/remote.sh" version > "$w/linked-version" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/linked-version" ] || { echo 'FAIL: linked code silently omitted from policy identity';exit 1; }
printf 'PASS: policy-remote\n'
