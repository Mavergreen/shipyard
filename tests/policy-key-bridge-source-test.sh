#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/key-bridge.md -- an authored client-stranding hard switch carries a literal public reason.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-key-bridge-source.XXXXXX");trap 'rm -rf "$w"' EXIT
root=$w/repo
policy_fixture "$root"
mkdir -p "$root/.github/workflows" "$root/build"
workflow=$root/.github/workflows/release.yml
generate() {
 cat <<'YAML' > "$workflow"
on: push
jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: |
YAML
 printf '%s\n' "$1" | sed 's/^/          /' >> "$workflow"
 git -C "$root" add .github
}
fail() { printf 'FAIL: policy key bridge source: %s\n' "$*" >&2;exit 1; }
run() {
 verdict=$1;want=$2;name=$3;status=0
 sh "$here/scripts/policy/workflow/script-location.sh" --contract key-bridge --root "$root" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || {
  [ ! -f "$w/$name.report" ] || cat "$w/$name.report" >&2
  fail "$name exited $status, wanted $want"
 }
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="key-bridge" && $3==verdict {found=1} END{exit !found}' "$w/$name.report" ||
  fail "$name did not report $verdict: $(cat "$w/$name.report")"
}
sign='sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh"'
generate "$sign --allow-key-change --key-change-reason 'Old key recovery ended and legacy clients are retired'"
run pass 0 direct
generate "$sign --allow-key-change"
run fail 1 missing
generate "$sign --allow-key-change --key-change-reason '   '"
run fail 1 blank
generate "$sign --allow-key-change --key-change-reason \"\$KEY_CHANGE_REASON\""
run blocked 2 computed-reason
generate "$sign --allow-key-change \"\$@\" --key-change-reason 'Switch approved in the recovery incident'"
run blocked 2 computed-options
generate "bash -c 'sh scripts/sign_and_appcast.sh --allow-key-change'"
run blocked 2 inline-shell-command
generate "$sign --pkg \"\$(asset_path)\" \\
  --allow-key-change --key-change-reason 'Emergency rekey after the old key was retired'"
run pass 0 continued-after-substitution
generate "$sign --allow-key-change
echo '--key-change-reason The later command does not document the call'"
run fail 1 unrelated-argument
generate "$sign --allow-key-change 2>--key-change-reason 'A redirection target cannot document a switch'"
run fail 1 redirection-target
generate "$sign --allow-key-change --key-change-reason 2>diagnostics"
run fail 1 redirection-descriptor
generate "$sign --allow-key-change 2>&1 --key-change-reason 'The opted-in switch is described here'"
run pass 0 redirection-with-reason
generate "echo '--allow-key-change'
$sign --pkg '--allow-key-change'
# spec: scripts/policy/explain/key-bridge.md -- a comment cannot opt in: $sign --allow-key-change"
run not-applicable 0 prose-and-option-value
printf '%s\n' '#!/bin/sh' "$sign --allow-key-change --key-change-reason 'A tracked wrapper records its recovery exception'" > "$root/build/sign.sh"
git -C "$root" add build
generate 'sh build/sign.sh'
run pass 0 tracked-wrapper

status=0
sh "$here/scripts/policy-check.sh" --root "$root" --format records > "$w/public-report" 2> "$w/public-error" || status=$?
awk -F '\t' '$1=="result" && $2=="key-bridge" && $3=="pass" {found=1} END{exit !found}' "$w/public-report" ||
 fail "the public checkout check did not select the rule: $(cat "$w/public-error") (exit $status)"
printf 'PASS: policy-key-bridge-source\n'
