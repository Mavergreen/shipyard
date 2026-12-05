#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/shell.sh -- inspect Python 3 in actual guest input, not unrelated CI steps.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/native-guest-python.XXXXXX"); trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
r=$w/product
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/guest.yml" <<'YAML'
name: CI
on: workflow_dispatch
jobs:
  hosted:
    runs-on: ubuntu-latest
    steps:
      - run: python3 -V
      - uses: vendor/other-action@v1
        with:
          run: python3 -V
  guest:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
        with:
          prepare: |
            # python3 is unavailable
            printf '%s\n' 'python3'
          run: |
            command -v python3 || :
            python -V
YAML
fixture="$r/.github/workflows/guest.yml"
cp "$fixture" "$w/clean"
run() {
  outcome=$1
  git -C "$r" add -A
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/input.next"
  mv "$w/input.next" "$w/input"
  sh "$here/scripts/policy/rules/shell.sh" no-python-native --root "$r" --snapshot "$w/input" --kind product > "$w/records"
  sh "$here/scripts/policy/format.sh" validate "$w/records"
  awk -F '\t' -v want="$outcome" '
    $1=="result" && $2=="no-python-native" && $3==want {n++}
    END {exit n!=1}
  ' "$w/records"
}
run pass
cat >> "$fixture" <<'YAML'
      - shell: mavericks
        run: result=$(env LANG=C /opt/bin/python3.12 -V)
YAML
run fail
grep -qF '.github/workflows/guest.yml' "$w/records"
grep -qF 'python3.12' "$w/records"
cp "$w/clean" "$fixture"
sed 's/python -V/exec python3 -V/' "$w/clean" > "$fixture"
run fail
grep -qF 'python3' "$w/records"
printf 'PASS: policy-native-guest-python\n'
