#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/build-step-parity.md -- compare effective shared build steps across explicit Linux and macOS roles.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-build-step-parity.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir -p "$r/.github/workflows"
git -C "$r" init -q
entry=.github/workflows/release.yml
workflow=$r/$entry
cat > "$w/shared" <<'YAML'
on: push
jobs:
  build:
    strategy:
      matrix:
        os: [ubuntu-latest, macos-26]
        preset: [x86_64, arm64]
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: shipyard-cmake --preset ${{ matrix.preset }} && shipyard-cmake --build --preset ${{ matrix.preset }}
      - run: shipyard-ctest --preset ${{ matrix.preset }}
YAML
run() {
 name=$1;expected=$2;message=$3;status=0
 git -C "$r" add -A
 sh "$here/scripts/policy/workflow/model.sh" build-step-parity --root "$r" --entry "$entry" --out "$w/$name" || status=$?
 [ "$status" = "$expected" ] && sh "$here/scripts/policy/format.sh" validate "$w/$name" && grep -Fq "$message" "$w/$name" || {
  printf 'FAIL: %s expected %s and %s, got %s\n' "$name" "$expected" "$message" "$status"
  [ ! -f "$w/$name" ] || cat "$w/$name"
  exit 1
 }
}
cp "$w/shared" "$workflow"
run common-matrix 0 'shared install, configure, build and test recipe'
awk '{if(/- run: shipyard-ctest/) {print "      - if: runner.os == \047macOS\047";sub(/- run:/,"  run:")} print}' "$w/shared" > "$workflow"
run mac-only-test 1 'host-specific'
sed 's|shipyard-cmake --build|cmake --build|' "$w/shared" > "$workflow"
run native-cmake 1 'shared build launchers'
awk '/run: shipyard-cmake --preset/ {sub(/run: /,"run: \"# note ");$0=$0 "\""} {print}' "$w/shared" > "$workflow"
run commented-configure 1 'configure, build and test in order'
sed 's|shipyard-ctest --preset ${{ matrix.preset }}|shipyard-ctest --preset unrelated|' "$w/shared" > "$workflow"
run recipe-config-drift 1 'same preset'
sed 's/ubuntu-latest, macos-26/ubuntu-latest/' "$w/shared" > "$workflow"
run linux-only 0 'no paired Linux and macOS build role'
awk '{print} /preset: \[x86_64, arm64\]/ {print "        exclude:";print "          - os: macos-26";print "            preset: x86_64"}' "$w/shared" > "$workflow"
run host-config-drift 1 'same build configurations'
printf 'PASS: policy-build-step-parity\n'
