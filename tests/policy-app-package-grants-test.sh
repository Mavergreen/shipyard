#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/app-package-grants.sh -- verify the exact declared package and App grants from separately obtained metadata.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/app-package-grants-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=Mavergreen/widget
root=$w/product
mkdir -p "$root/.github/workflows"
git -C "$root" init -q -b main
git -C "$root" remote add origin https://github.com/Mavergreen/widget.git
cat > "$root/.github/workflows/ci.yml" <<'YAML'
name: CI
on:
  push:
    branches: [main]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
      - uses: actions/create-github-app-token@v2
        with:
          app-id: ${{ vars.PINS_BOT_APP_ID }}
          private-key: ${{ secrets.PINS_BOT_PRIVATE_KEY }}
YAML
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'main workflows'
rev=$(git -C "$root" rev-parse HEAD)
sh "$policy/remote.sh" export --root "$root" --repo "$repo" --revision "$rev" > "$w/desired"
source=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/desired")
cat > "$w/observations.json" <<JSON
{"schema":"shipyard-app-package-grants/v1","execution_authority":"none","repository":"$repo","repository_id":42,
 "organization_id":27,"source_revision":"$rev","source_digest":"$source",
 "sampled_at":"2026-12-05T18:30:00Z",
 "app_locator":"app-installation-metadata:$repo/13",
 "app_metadata":{"schema":"github-app-access-metadata/v1","repository_id":42,"organization_id":27,"installation_id":13,
 "app_id":52,"app_slug":"mavergreen-pins-bot","repository_selection":"selected","selected_repository":true,
 "suspended":false,"permissions":{"contents":"write","metadata":"read"}},
 "package_access":{"execution_authority":"none","repository":"$repo","repository_id":42,"organization_id":27,
 "source_revision":"$rev","source_digest":"$source","actor":"reviewer","actor_id":46,
 "resource_name":"mavericks-vm-images","resource_id":64,"observation_stage":"browser-settings",
 "observation_status":"observed","complete":true,"current_role":"write","needs_change":false}}
JSON
verify() {
  status=0
  sh "$policy/app-package-grants.sh" --root "$root" --repo "$repo" --revision "$rev" --observations "$2" > "$w/report" 2> "$w/errors" || status=$?
  [ "$status" = "$1" ] || { cat "$w/report" "$w/errors" >&2; printf 'FAIL: grant review returned %s, wanted %s\n' "$status" "$1"; exit 1; }
  sh "$policy/format.sh" validate "$w/report"
}
result() { grep -Fq "$(printf 'result\tapp-package-grants\t%s\t' "$1")" "$w/report"; }
# spec: scripts/policy/app-package-grants.awk -- invalid sample times cannot authorize grant or preview verdicts.
bad_sample=
invalid_sample() {
  sample_case=$1
  status=0
  sh "$policy/app-package-grants.sh" --root "$root" --repo "$repo" --revision "$rev" --observations "$2" > "$w/report" 2> "$w/errors" || status=$?
  if [ "$status" != 2 ];then
    bad_sample="$bad_sample $sample_case=$status"
  else
    sh "$policy/format.sh" validate "$w/report"
    result blocked
    grep -Fxq "$(printf 'identity\treported-sampled-at\t-')" "$w/report"
  fi
}
verify 0 "$w/observations.json"
result pass
sed 's/2026-12-05T18:30:00Z/2026-12-05T24:00:00Z/' "$w/observations.json" > "$w/impossible-sample"
invalid_sample grant "$w/impossible-sample"
# spec: scripts/policy/app-package-grants.sh -- matching evidence cannot pass when the repository origin changes during review.
grant_real_git=$(command -v git)
grant_origin_seen=$w/origin-seen
export grant_real_git grant_origin_seen
mkdir "$w/git-reader"
cat > "$w/git-reader/git" <<'STUB'
#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-app-package-grants-test.sh -- simulate a checkout origin change or refusal after its first read.
last=
for arg do last=$arg; done
case "$last" in
  remote.origin.url)
    if [ -f "$grant_origin_seen" ]; then
      case "$grant_origin_change" in
        replaced) printf '%s\n' https://github.com/Mavergreen/other.git; exit 0;;
        denied) exit 128;;
      esac
    fi
    : > "$grant_origin_seen";;
esac
exec "$grant_real_git" "$@"
STUB
chmod +x "$w/git-reader/git"
for grant_origin_change in replaced denied; do
  rm -f "$grant_origin_seen"
  export grant_origin_change
  ( PATH="$w/git-reader:$PATH"; export PATH; verify 2 "$w/observations.json" ) || exit 1
  result blocked
  grep -Fq 'the source or provider observations changed during verification' "$w/report"
  grep -Fxq "$(printf 'identity\tpins-app-metadata\tblocked')" "$w/report"
  grep -Fxq "$(printf 'identity\tvm-package-grant\tblocked')" "$w/report"
done
sed 's/"current_role":"write","needs_change":false/"current_role":"read","needs_change":true/' "$w/observations.json" > "$w/variant"
verify 1 "$w/variant"
result fail
sed 's/"selected_repository":true/"selected_repository":false/' "$w/observations.json" > "$w/variant"
verify 1 "$w/variant"
result fail
sed 's/"observation_status":"observed","complete":true/"observation_status":"denied","complete":false/' "$w/observations.json" > "$w/variant"
verify 2 "$w/variant"
result blocked
sed 's/"installation_id":13/"installation_id":14/' "$w/observations.json" > "$w/variant"
verify 2 "$w/variant"
result blocked
sed 's/"repository_id":42,"organization_id":27,"installation_id"/"repository_id":54,"organization_id":27,"installation_id"/' "$w/observations.json" > "$w/variant"
verify 2 "$w/variant"
result blocked
# spec: scripts/policy/app-package-grants.awk -- consume the supplied no-authority Fleet preview without inventing separate App evidence.
preview() {
  cat > "$w/fleet-package.json" <<JSON
{"schema":"fleet/v1","command":"configure","generated":"2026-12-05T18:30:00Z",
 "evidence_kind":"package-access-preview/v1","execution_authority":"none","repository":"$repo",
 "repository_id":42,"organization_id":27,"source_revision":"$rev","source_digest":"$source",
 "actor":"reviewer","actor_id":46,"resource_name":"mavericks-vm-images","resource_id":64,
 "observation_stage":"$1","observation_status":"$2","complete":$3,"current_role":"$4","needs_change":$5}
JSON
}
outcomes() {
  grep -Fq "$(printf 'identity\tpins-app-metadata\t%s' "$1")" "$w/report"
  grep -Fq "$(printf 'identity\tvm-package-grant\t%s' "$2")" "$w/report"
}
preview browser-settings observed true write false
verify 2 "$w/fleet-package.json"
result blocked
outcomes blocked pass

sed '/      - uses: actions\/create-github-app-token@v2/,$d' "$root/.github/workflows/ci.yml" > "$w/vm-only"
cp "$w/vm-only" "$root/.github/workflows/ci.yml"
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'VM workflow only'
rev=$(git -C "$root" rev-parse HEAD)
sh "$policy/remote.sh" export --root "$root" --repo "$repo" --revision "$rev" > "$w/desired"
source=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/desired")
preview browser-settings observed true write false
verify 0 "$w/fleet-package.json"
result pass
outcomes not-applicable pass
sed 's/2026-12-05T18:30:00Z/2000-02-29T18:30:00Z/' "$w/fleet-package.json" > "$w/historical-preview"
verify 0 "$w/historical-preview"
result pass
grep -Fxq "$(printf 'identity\treported-sampled-at\t2000-02-29T18:30:00Z')" "$w/report"
sed 's/2026-12-05T18:30:00Z/2026-02-29T18:30:00Z/' "$w/fleet-package.json" > "$w/impossible-preview"
invalid_sample fleet-preview "$w/impossible-preview"
[ -z "$bad_sample" ] || { echo "FAIL: grant receiver accepted impossible UTC timestamps:$bad_sample";exit 1; }
for invalid in actor source repository command marker authority; do
  case "$invalid" in
    actor) sed 's/"actor_id":46/"actor_id":0/' "$w/fleet-package.json" > "$w/fleet-invalid";;
    source) sed 's/"source_digest":"[^"]*"/"source_digest":"other"/' "$w/fleet-package.json" > "$w/fleet-invalid";;
    repository) sed 's/"repository":"Mavergreen\/widget"/"repository":"Mavergreen\/other"/' "$w/fleet-package.json" > "$w/fleet-invalid";;
    command) sed 's/"command":"configure"/"command":"preflight"/' "$w/fleet-package.json" > "$w/fleet-invalid";;
    marker) sed 's/"evidence_kind":"package-access-preview\/v1"/"evidence_kind":"other"/' "$w/fleet-package.json" > "$w/fleet-invalid";;
    authority) sed 's/"execution_authority":"none"/"execution_authority":"apply"/' "$w/fleet-package.json" > "$w/fleet-invalid";;
  esac
  verify 2 "$w/fleet-invalid"
  result blocked
done
preview browser-settings observed true read true
verify 1 "$w/fleet-package.json"
result fail
outcomes not-applicable fail
preview package-metadata-recheck denied false "" false
verify 2 "$w/fleet-package.json"
result blocked
outcomes not-applicable blocked
printf 'name: Empty route\non: push\njobs:\n  local:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo local\n' > "$root/.github/workflows/ci.yml"
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'ordinary checkout workflow'
rev=$(git -C "$root" rev-parse HEAD)
verify 0 "$w/observations.json"
result not-applicable
printf 'PASS: policy-app-package-grants\n'
