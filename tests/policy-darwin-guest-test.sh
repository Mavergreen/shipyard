#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/darwin-guest.md -- place explicitly required Mavericks suites in the actual guest on an Ubuntu runner.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-darwin-guest.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
mkdir -p "$r/.github/workflows" "$r/tests"
git -C "$r" init -q
entry=.github/workflows/release.yml
source=$r/$entry
printf '#!/bin/sh\n# platform: macOS-only -- probes Darwin filesystem behavior\nexit 0\n' > "$r/tests/probe.sh"
cat > "$w/action" <<'YAML'
on: push
jobs:
  acceptance:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/mavericks-vm@v1
        with:
          run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" --required-guest tests/probe.sh
YAML
cat > "$w/shell" <<'YAML'
on: push
jobs:
  acceptance:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/mavericks-vm@v1
        with:
          custom-shell-name: vm
      - shell: vm {0}
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" --required-guest tests/probe.sh
YAML
run() {
 name=$1;expected=$2;detail=$3;status=0
 git -C "$r" add -A
 sh "$here/scripts/policy/workflow/model.sh" darwin-guest --root "$r" --entry "$entry" --out "$w/$name" || status=$?
 [ "$status" = "$expected" ] && sh "$here/scripts/policy/format.sh" validate "$w/$name" && grep -Fq "$detail" "$w/$name" || {
  printf 'FAIL: %s expected %s and %s, got %s\n' "$name" "$expected" "$detail" "$status"
  [ ! -f "$w/$name" ] || cat "$w/$name"
  exit 1
 }
}
cp "$w/action" "$source"
run vm-action 0 'required guest suite tests/probe.sh'
sed '/uses: actions\/checkout@v7/d' "$w/action" > "$source"
run missing-source-checkout 2 'guest route for tests/probe.sh'
awk '{print} /with:/ {print "          sync: no"}' "$w/action" > "$source"
run unbound-suite-input 2 'guest route for tests/probe.sh'
sed 's/ubuntu-latest/macos-26/' "$w/action" > "$source"
run macos-runner 1 'Ubuntu runner'
sed 's/          run:/          prepare:/' "$w/action" > "$source"
run uncached-prepare 0 'required guest suite tests/probe.sh'
awk '{print} /with:/ {print "          cache-after-prepare: true"}' "$source" > "$w/cache"
cp "$w/cache" "$source"
run cached-prepare 1 'cached prepare'
cp "$w/shell" "$source"
run prepared-shell 0 'required guest suite tests/probe.sh'
sed 's/shell: vm {0}/shell: bash/' "$w/shell" > "$source"
run host-shell 1 'host shell'
sed 's/custom-shell-name: vm/custom-shell-name: other/' "$w/shell" > "$source"
run missing-prepared-shell 1 'host shell'
sed 's/tests\/probe.sh/tests\/missing.sh/' "$w/action" > "$source"
run absent-suite 1 'tracked suite tests/missing.sh'
sed 's/sh "$SHIPYARD_SCRIPTS\/run-repo-tests.sh" --required-guest tests\/probe.sh/sh tests\/probe.sh/' "$w/action" > "$source"
run ordinary-test 0 'no explicit required guest suite'
printf 'PASS: policy-darwin-guest\n'
