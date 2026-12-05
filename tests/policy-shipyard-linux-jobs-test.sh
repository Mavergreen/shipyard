#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/shipyard-linux-jobs.sh -- Shipyard workflow source always uses Linux and leaves installed Mac tests to the existing maintainer boxes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/shipyard-linux-jobs.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
git init -q "$r"
mkdir -p "$r/.github/workflows" "$r/.github/actions/test"
workflow=$r/.github/workflows/release.yml
local_action=$r/.github/actions/test/action.yml
cat > "$w/base" <<'YAML'
on: push
jobs:
  linux:
    runs-on: ubuntu-latest
    steps:
      - run: |
          echo 'runs-on: macos-latest'
      - uses: ./.github/actions/test
  publish:
    uses: ./.github/workflows/publish.yml
YAML
cat > "$w/call" <<'YAML'
on: workflow_call
jobs:
  publish:
    runs-on: ubuntu-24.04-arm
    steps:
      - run: echo production
YAML
cat > "$w/action" <<'YAML'
name: test
runs:
  using: composite
  steps:
    - shell: sh
      run: echo test
YAML
cp "$w/base" "$workflow"
cp "$w/call" "$r/.github/workflows/publish.yml"
cp "$w/action" "$local_action"
git -C "$r" add -A
fail() { printf 'FAIL: policy-shipyard-linux-jobs: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;root=$2;name=$3
 status=0
 sh "$here/scripts/policy/workflow/shipyard-linux-jobs.sh" --root "$root" --out "$w/$name.report" > "$w/$name.log" 2>&1 || status=$?
 [ "$status" = "$wanted" ] || { cat "$w/$name.log";fail "$name exits $status, expected $wanted"; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 0 "$r" linux
sed 's/runs-on: ubuntu-24.04-arm/runs-on: macos-latest/' "$w/call" > "$r/.github/workflows/publish.yml"
run 1 "$r" mac
cp "$w/call" "$r/.github/workflows/publish.yml"
sed 's|uses: ./\.github/actions/test|uses: Mavergreen/mavericks-vm@v1|' "$w/base" > "$workflow"
run 1 "$r" vm
sed 's|uses: ./\.github/workflows/publish.yml|uses: Example/Other/.github/workflows/release.yml@main|' "$w/base" > "$workflow"
run 2 "$r" external
cp "$w/base" "$workflow"
sed 's/shell: sh/shell: mavericks/' "$w/action" > "$local_action"
run 1 "$r" nested
cp "$w/action" "$local_action"
sed 's/runs-on: ubuntu-latest/runs-on: ${{ matrix.os }}/' "$w/base" > "$workflow"
run 2 "$r" dynamic
run 0 "$here" production
printf 'PASS: policy-shipyard-linux-jobs\n'
