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
verify 0 "$w/observations.json"
result pass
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
printf 'name: Empty route\non: push\njobs:\n  local:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo local\n' > "$root/.github/workflows/ci.yml"
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'ordinary checkout workflow'
rev=$(git -C "$root" rev-parse HEAD)
verify 0 "$w/observations.json"
result not-applicable
printf 'PASS: policy-app-package-grants\n'
