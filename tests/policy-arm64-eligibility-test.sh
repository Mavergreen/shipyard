#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/arm64-eligibility.md -- prove an eligible arm64 build-tool use against declared package and consumer source.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-arm64-eligibility.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/cmake" "$w/consumer"
cat > "$w/cmake/INGREDIENTS.md" <<'DATA'
## Conformance deviations
- arm64:usr/local/mavergreen/cmake/bin/*: developers and CI on Apple Silicon use CMake to build Mavericks artifacts.
DATA
cat > "$w/consumer/CMakePresets.json" <<'DATA'
{"version":6,"include":["/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json"],"configurePresets":[{"name":"x86_64","inherits":"mavericks-x86_64"}],"buildPresets":[{"name":"x86_64","configurePreset":"x86_64"}]}
DATA
cat > "$w/source" <<'DATA'
on: push
jobs:
  build:
    runs-on: macos-26
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: shipyard-cmake --preset x86_64 -DPRODUCT=ON
      - run: shipyard-cmake --build --preset x86_64
DATA
cp "$w/source" "$w/workflow.yml"
run() {
 expected=$1;actual=0
 sh "$SELF/scripts/policy/arm64-cmake-use.sh" "$w/cmake" "$w/consumer" "$w/workflow.yml" > "$w/result" || actual=$?
 [ "$actual" -eq "$expected" ] || { cat "$w/result";printf 'expected %s, got %s\n' "$expected" "$actual" >&2;exit 1; }
 sh "$SELF/scripts/policy/format.sh" validate "$w/result"
}
run 0
grep -q 'eligible CMake use in build' "$w/result"
sed 's/runs-on: macos-26/runs-on: macos-26-intel/' "$w/source" > "$w/workflow.yml"
run 1
sed 's/- run: shipyard-cmake --build/- run: echo shipyard-cmake --build/' "$w/source" > "$w/workflow.yml"
run 1
sed '/- uses: Mavergreen/s/- uses:/- if: ${{ false }}\
        uses:/' "$w/source" > "$w/workflow.yml"
run 1
sed '/- uses: actions\/checkout/s/$/\
        with: { ref: unrelated }/' "$w/source" > "$w/workflow.yml"
run 1
cp "$w/source" "$w/workflow.yml"
sed 's/mavericks-x86_64/macos-arm64/' "$w/consumer/CMakePresets.json" > "$w/different"
mv "$w/different" "$w/consumer/CMakePresets.json"
run 1
printf '{bad\n' > "$w/consumer/CMakePresets.json"
run 2
printf 'PASS: policy-arm64-eligibility\n'
