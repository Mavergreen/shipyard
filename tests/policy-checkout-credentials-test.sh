#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/checkout-credentials.sh -- authored Actions checkout steps must explicitly disable persistence.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-checkout-credentials.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r";mkdir -p "$r/.github/workflows" "$r/.github/actions/demo"
S=$here/scripts/policy/workflow/checkout-credentials.sh
fail() { printf 'FAIL: policy-checkout-credentials: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;root=$2;verdict=$3
 status=0
 sh "$S" --root "$root" > "$w/report" || status=$?
 [ "$status" = "$wanted" ] || { cat "$w/report";fail "exit $status, expected $wanted"; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="checkout-credentials-scoped" && $3==verdict {n++} END{exit !n}' "$w/report" ||
  fail "missing $verdict checkout verdict"
}
run 0 "$r" not-applicable
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: workflow_dispatch
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - run: |
          echo 'uses: actions/checkout@v7'
      # uses: actions/checkout@v7
      - uses: Actions/Checkout@v7
        with: { persist-credentials: 'false' }
YAML
git -C "$r" add .github/workflows/ci.yml
run 0 "$r" pass
sed -i.bak "s/credentials: 'false'/credentials: 'true'/" "$r/.github/workflows/ci.yml"
run 1 "$r" fail
sed -i.bak 's/persist-credentials: ..*/persist-credentials: "${{ inputs.persist }}" }/' "$r/.github/workflows/ci.yml"
run 2 "$r" blocked
sed -i.bak 's/with: .*/with: { fetch-depth: 0 }/' "$r/.github/workflows/ci.yml"
run 1 "$r" fail
sed -i.bak 's/with: .*/with: { persist-credentials: false }/' "$r/.github/workflows/ci.yml"
cat > "$r/.github/actions/demo/action.yml" <<'YAML'
name: demo
runs:
  using: composite
  steps:
    - uses: actions/checkout@v7
YAML
run 1 "$r" fail
awk -F '\t' '$1=="result" && $3=="fail" && $4~/^\.github\/actions\/demo\/action[.]yml:/ {n++} END{exit n!=1}' "$w/report" ||
 fail 'candidate composite checkout was missed'
run 0 "$here" pass
sh "$here/scripts/policy/workflow/model.sh" read "$here/.github/workflows/release.yml" --out "$w/release.model"
awk -F '\t' '
 $1=="scalar" && $2=="$/permissions/contents" && $4=="read" {defaults++}
 $1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/permissions\/contents$/ && $4=="write" {
  if($2~/^[$]\/jobs\/(publish|major-tag)\//)writers++
  else extra++
 }
 END{exit defaults!=1 || writers!=2 || extra}' "$w/release.model" ||
 fail 'Shipyard release must grant contents write authority only to its explicit write jobs'
printf 'PASS: policy-checkout-credentials\n'
