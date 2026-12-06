#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/repo-settle-complete.md -- typed supplied observations must cover the reviewed branch move, policy and package disposition.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
policy=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-settlement-readback.XXXXXX");trap 'rm -rf "$w"' EXIT
root=$w/product
mkdir -p "$root/.github/workflows" "$w/bin"
git -C "$root" init -q -b main
git -C "$root" remote add origin https://github.com/Mavergreen/widget.git
cat > "$root/.github/workflows/ci.yml" <<'YAML'
name: PR CI
on:
  pull_request:
    branches: [main]
jobs:
  vm:
    runs-on: macos-26
    steps:
      - uses: Mavergreen/mavericks-vm@v1
      - uses: actions/create-github-app-token@v2
        with:
          app-id: ${{ vars.PINS_BOT_APP_ID }}
          private-key: ${{ secrets.PINS_BOT_PRIVATE_KEY }}
  required:
    name: required (ci)
    needs: [vm]
    if: always()
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with:
          needs: ${{ toJSON(needs) }}
YAML
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'main workflows'
main=$(git -C "$root" rev-parse HEAD)
bootstrap=1111111111111111111111111111111111111111
cat > "$w/bin/gh" <<'SH'
#!/bin/sh
if [ "${SETTLEMENT_READBACK_OFFLINE:-no}" = yes ]; then
 printf '%s\n' 'unexpected provider call' > "$SETTLEMENT_PROVIDER_MARKER"
 exit 99
fi
[ "$1" = api ] || exit 99
for arg do
 case "$arg" in -X|--method=POST|POST|PUT|PATCH|DELETE)exit 99;;esac
done
case "$*" in
 *repos/Mavergreen/widget/branches\?per_page=100*)
  printf 'page\t2\nbranch\tmain\t%s\nbranch\tbootstrap\t%s\n' "$SETTLEMENT_MAIN" "$SETTLEMENT_BOOTSTRAP";;
 *repos/Mavergreen/widget/pulls*)
  [ "${SETTLEMENT_REVIEW_EMPTY:-no}" = yes ] || printf '17\tbootstrap\tMavergreen/widget\n';;
 *repos/Mavergreen/widget*default_branch*)printf 'bootstrap\n';;
 *repos/Mavergreen/widget*full_name*)printf '42\tMavergreen/widget\n';;
 *)exit 99;;
esac
SH
chmod +x "$w/bin/gh"
SETTLEMENT_MAIN=$main
SETTLEMENT_BOOTSTRAP=$bootstrap
SETTLEMENT_PROVIDER_MARKER=$w/provider
PATH=$w/bin:$PATH
export SETTLEMENT_MAIN SETTLEMENT_BOOTSTRAP SETTLEMENT_PROVIDER_MARKER PATH
sh "$here/scripts/setup-family-repo.sh" settle-review widget 'required (ci)' > "$w/review"
SETTLEMENT_REVIEW_EMPTY=yes sh "$here/scripts/setup-family-repo.sh" settle-review widget 'required (ci)' > "$w/empty-review"
sh "$policy/format.sh" validate "$w/review"
shasum -a 256 < "$w/review" > "$w/hash"
read -r review_digest rest < "$w/hash"
sh "$policy/remote.sh" export --root "$root" --repo Mavergreen/widget --revision "$main" > "$w/desired"
source=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/desired")
cat > "$w/readback.json" <<JSON
{
 "schema":"shipyard-settlement-readback/v1","execution_authority":"none","sampled_at":"2026-12-05T17:25:00Z","repository":"Mavergreen/widget","repository_id":42,"organization_id":27,
 "branches":{"main_revision":"$main","default":"main","bootstrap":"bootstrap","bootstrap_revision":"$bootstrap"},
 "bootstrap_open_pulls":[],"retargeted_pulls":[{"number":17,"state":"open","base":"main","repository_id":42}],
 "repository_settings":{"visibility":"public","has_issues":true,"has_projects":true,"has_wiki":false,
   "allow_squash_merge":true,"allow_merge_commit":true,"allow_rebase_merge":true,"allow_auto_merge":true,
   "delete_branch_on_merge":false,"default_branch":"main"},
 "actions_settings":{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false},
 "classic_protection":{"strict":false,"enforce_admins":false,"allow_force_pushes":false,"allow_deletions":false,
   "required_pull_request_reviews":null,"restrictions":null,"contexts":["required (ci)"],
   "checks":[{"context":"required (ci)","app_id":15368}]},
 "app_access":{"execution_authority":"none","source_revision":"$main","source_digest":"$source",
   "locator":"app-installation-metadata:Mavergreen/widget/23",
   "metadata":{"schema":"github-app-access-metadata/v1","repository_id":42,"organization_id":27,
     "app_id":52,"installation_id":23,"app_slug":"mavergreen-pins-bot","repository_selection":"selected",
     "selected_repository":true,"suspended":false,"permissions":{"contents":"write","metadata":"read"}}},
 "package_access":{"repository":"Mavergreen/widget","repository_id":42,"organization_id":27,
   "resource_name":"mavericks-vm-images","resource_id":38,"actor":"reviewer","actor_id":13,
   "source_revision":"$main","source_digest":"$source","execution_authority":"none","complete":true,
   "observation_stage":"browser-settings","observation_status":"observed","current_role":"write","needs_change":false}
}
JSON
SETTLEMENT_READBACK_OFFLINE=yes
export SETTLEMENT_READBACK_OFFLINE
verify() {
 sh "$policy/remote.sh" settle-report --root "$root" --repo Mavergreen/widget --expected-main "$main" \
  --review "${1:-$w/review}" --review-sha256 "${2:-$review_digest}"
}
verify < "$w/readback.json" > "$w/report" || { cat "$w/report";exit 1; }
sh "$policy/format.sh" validate "$w/report"
awk -F '\t' '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="repo-settle-complete" && $3=="pass" && $4=="Mavergreen/widget" &&
 $5~/declared grants match the reviewed main/ {r++}
 END{exit !(authority==1 && r==1)}
' "$w/report"
# spec: scripts/policy/settle-report.sh -- retained reports need a real UTC date, without a freshness window.
sed 's/2026-12-05T17:25:00Z/2000-02-29T17:25:00Z/' "$w/readback.json" > "$w/leap-readback"
verify < "$w/leap-readback" > "$w/report" || { echo 'FAIL: rejected a valid historical settlement date';exit 1; }
grep -Fxq "$(printf 'identity\treported-sampled-at\t2000-02-29T17:25:00Z')" "$w/report"
sed 's/2026-12-05T17:25:00Z/1900-02-29T17:25:00Z/' "$w/readback.json" > "$w/impossible-readback"
rc=0;verify < "$w/impossible-readback" > "$w/report" || rc=$?
[ "$rc" = 2 ] || { echo "FAIL: settlement accepted impossible UTC date (exit $rc)";exit 1; }
sh "$policy/format.sh" validate "$w/report"
grep -Fq "$(printf 'result\trepo-settle-complete\tblocked\t')" "$w/report"
grep -Fxq "$(printf 'identity\treported-sampled-at\t-')" "$w/report"
# spec: scripts/policy/settle-report.sh -- a matching supplied digest cannot promote dirty bytes concealed by Git index hints.
cp "$root/.github/workflows/ci.yml" "$w/original-ci.yml"
git -C "$root" update-index --assume-unchanged .github/workflows/ci.yml
printf '\n# Different bytes, same declared jobs.\n' >> "$root/.github/workflows/ci.yml"
[ -z "$(git -C "$root" status --porcelain --untracked-files=no)" ] || {
 echo 'FAIL: fixture did not hide the tracked edit from status';exit 1;
}
sh "$policy/remote.sh" export --root "$root" --repo Mavergreen/widget --revision "$main" > "$w/modified-desired"
modified_source=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/modified-desired")
[ "$source" != "$modified_source" ] || { echo 'FAIL: the changed workflow retained its source digest';exit 1; }
sed "s/$source/$modified_source/g" "$w/readback.json" > "$w/modified-readback"
rc=0;verify < "$w/modified-readback" > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/report" ] || { echo "FAIL: settlement certified uncommitted source (exit $rc)";exit 1; }
grep -Fq 'declared settlement source differs from the committed main tree' "$w/error"
cp "$w/original-ci.yml" "$root/.github/workflows/ci.yml"
git -C "$root" update-index --no-assume-unchanged .github/workflows/ci.yml
for change in missing-branch retained-pull wrong-pull closed-pull wrong-pull-base stale-workflow-policy wrong-context missing-protection package-unread package-read wrong-package-source write-authority \
 app-withheld app-unselected app-suspended app-wrong-repository app-wrong-organization app-wrong-source app-wrong-locator app-read-only app-write-authority;
do
 case "$change" in
  missing-branch) sed 's/"bootstrap":"bootstrap"/"bootstrap":"missing"/' "$w/readback.json" > "$w/candidate";;
  retained-pull) sed 's/"bootstrap_open_pulls":\[\]/"bootstrap_open_pulls":[17]/' "$w/readback.json" > "$w/candidate";;
  wrong-pull) sed 's/"number":17/"number":18/' "$w/readback.json" > "$w/candidate";;
  closed-pull) sed 's/"state":"open","base":"main"/"state":"closed","base":"main"/' "$w/readback.json" > "$w/candidate";;
  wrong-pull-base) sed 's/"state":"open","base":"main"/"state":"open","base":"other"/' "$w/readback.json" > "$w/candidate";;
  stale-workflow-policy) sed 's/"default_workflow_permissions":"read"/"default_workflow_permissions":"write"/' "$w/readback.json" > "$w/candidate";;
  wrong-context) sed 's/required (ci)/required (other)/g' "$w/readback.json" > "$w/candidate";;
  missing-protection) sed 's/"strict":false, //' "$w/readback.json" | sed 's/"strict":false,//' > "$w/candidate";;
  app-withheld) sed '/^ "app_access":/,/^ "package_access":/{ /^ "package_access":/!d; }' "$w/readback.json" > "$w/candidate";;
  app-unselected) sed 's/"selected_repository":true/"selected_repository":false/' "$w/readback.json" > "$w/candidate";;
  app-suspended) sed 's/"suspended":false/"suspended":true/' "$w/readback.json" > "$w/candidate";;
  app-wrong-repository) sed '/"metadata":{"schema":/s/"repository_id":42/"repository_id":43/' "$w/readback.json" > "$w/candidate";;
  app-wrong-organization) sed '/"metadata":{"schema":/s/"organization_id":27/"organization_id":28/' "$w/readback.json" > "$w/candidate";;
  app-wrong-source) sed "/^ \"app_access\":/s/$source/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/" "$w/readback.json" > "$w/candidate";;
  app-wrong-locator) sed 's|widget/23|widget/24|' "$w/readback.json" > "$w/candidate";;
  app-read-only) sed 's/"contents":"write"/"contents":"read"/' "$w/readback.json" > "$w/candidate";;
  app-write-authority) sed '/^ "app_access":/s/"execution_authority":"none"/"execution_authority":"apply"/' "$w/readback.json" > "$w/candidate";;
  package-unread) sed 's/"complete":true/"complete":false/;s/"observation_status":"observed"/"observation_status":"denied"/' "$w/readback.json" > "$w/candidate";;
  package-read) sed 's/"current_role":"write"/"current_role":"read"/' "$w/readback.json" > "$w/candidate";;
  write-authority) sed 's/"execution_authority":"none"/"execution_authority":"apply"/' "$w/readback.json" > "$w/candidate";;
  wrong-package-source) sed "s/$source/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/" "$w/readback.json" > "$w/candidate";;
 esac
 if cmp -s "$w/candidate" "$w/readback.json";then echo "FAIL: $change did not alter its fixture";exit 1;fi
 rc=0;verify < "$w/candidate" > "$w/report" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: $change unexpectedly settled";exit 1; }
 sh "$policy/format.sh" validate "$w/report"
 awk -F '\t' '$1=="result" && $2=="repo-settle-complete" && $3=="blocked" {n++} END{exit n!=1}' "$w/report"
done
# spec: scripts/policy/settle-report.awk -- two matching receipts cannot override the declared auto-merge policy.
sed 's/"allow_auto_merge":true/"allow_auto_merge":false/' "$w/review" > "$w/disabled-review"
sed 's/"allow_auto_merge":true/"allow_auto_merge":false/' "$w/readback.json" > "$w/disabled-readback"
if cmp -s "$w/disabled-review" "$w/review" || cmp -s "$w/disabled-readback" "$w/readback.json";then
 echo 'FAIL: auto-merge fixture did not change both supplied inputs';exit 1
fi
shasum -a 256 < "$w/disabled-review" > "$w/hash"
read -r disabled_review_digest rest < "$w/hash"
rc=0;verify "$w/disabled-review" "$disabled_review_digest" < "$w/disabled-readback" > "$w/report" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: matching disabled auto-merge unexpectedly settled';exit 1; }
sh "$policy/format.sh" validate "$w/report"
awk -F '\t' '
 $1=="result" && $2=="repo-settle-complete" && $3=="blocked" && $5~/auto-merge.*declared source policy/ {n++}
 END{exit n!=1}
' "$w/report"
# spec: scripts/policy/settle-report.awk -- an observed empty review is distinct from missing reviewed pull inventory.
sed 's/"retargeted_pulls":\[{"number":17,"state":"open","base":"main","repository_id":42}\]/"retargeted_pulls":[]/' "$w/readback.json" > "$w/empty-readback"
if cmp -s "$w/empty-readback" "$w/readback.json";then echo 'FAIL: fixture did not remove the retargeted pull';exit 1;fi
awk -F '\t' '$1=="identity" && $2=="retarget-pulls" && $3=="-" {n++} END{exit n!=1}' "$w/empty-review"
shasum -a 256 < "$w/empty-review" > "$w/hash"
read -r empty_review_digest rest < "$w/hash"
verify "$w/empty-review" "$empty_review_digest" < "$w/empty-readback" > "$w/report" || { cat "$w/report";exit 1; }
sh "$policy/format.sh" validate "$w/report"
awk -F '\t' '$1=="result" && $2=="repo-settle-complete" && $3=="pass" {n++} END{exit n!=1}' "$w/report"
for shape in missing blank;do
 awk -F '\t' -v shape="$shape" 'BEGIN{OFS=FS}
  $1=="identity" && $2=="retarget-pulls" {if(shape=="missing")next; $3=""}
  $1=="end" && shape=="missing" {$2--}
  {print}
 ' "$w/empty-review" > "$w/incomplete-review"
 shasum -a 256 < "$w/incomplete-review" > "$w/hash"
 read -r incomplete_review_digest rest < "$w/hash"
 rc=0;verify "$w/incomplete-review" "$incomplete_review_digest" < "$w/empty-readback" > "$w/report" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: $shape reviewed pull inventory unexpectedly settled";exit 1; }
 sh "$policy/format.sh" validate "$w/report"
 awk -F '\t' '
  $1=="result" && $2=="repo-settle-complete" && $3=="blocked" && $5~/reviewed pull request inventory is unavailable/ {n++}
  END{exit n!=1}
 ' "$w/report"
done
# spec: scripts/policy/settle-report.sh -- a changed Git remote invalidates the reviewed source identity even with the same clean commit.
SETTLEMENT_REAL_GIT=$(command -v git)
SETTLEMENT_SOURCE_ROOT=$root
SETTLEMENT_ORIGIN_CHANGED=$w/origin-changed
export SETTLEMENT_REAL_GIT SETTLEMENT_SOURCE_ROOT SETTLEMENT_ORIGIN_CHANGED
cat > "$w/bin/git" <<'GIT'
#!/bin/sh
set -eu
if [ ! -e "$SETTLEMENT_ORIGIN_CHANGED" ];then
 case " $* " in
  *' config --local --no-includes --get-all remote.origin.url ')
   "$SETTLEMENT_REAL_GIT" "$@"
   "$SETTLEMENT_REAL_GIT" -C "$SETTLEMENT_SOURCE_ROOT" remote set-url origin https://github.com/Mavergreen/other.git
   : > "$SETTLEMENT_ORIGIN_CHANGED"
   exit 0;;
 esac
fi
exec "$SETTLEMENT_REAL_GIT" "$@"
GIT
chmod +x "$w/bin/git"
rc=0;verify < "$w/readback.json" > "$w/report" || rc=$?
[ -e "$SETTLEMENT_ORIGIN_CHANGED" ] && [ "$(git -C "$root" rev-parse HEAD)" = "$main" ] &&
 [ -z "$(git -C "$root" status --porcelain --untracked-files=no)" ] || {
 echo 'FAIL: fixture did not change only the settlement origin';exit 1;
}
[ "$rc" = 2 ] || { echo 'FAIL: changed checkout origin unexpectedly settled';exit 1; }
sh "$policy/format.sh" validate "$w/report"
awk -F '\t' '
 $1=="result" && $2=="repo-settle-complete" && $3=="blocked" && $5~/checkout origin or source changed/ {n++}
 END{exit n!=1}
' "$w/report"
[ ! -e "$SETTLEMENT_PROVIDER_MARKER" ]
printf '%s\n' 'PASS: policy-settlement-readback'
