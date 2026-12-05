#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/modern-smoke-source.sh -- verify the direct same-run package route to an arm64 smoke action.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/modern-smoke-source-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
checker=$here/scripts/policy/workflow/modern-smoke-source.sh
cat > "$w/release.yml" <<'YAML'
jobs:
  ver:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.version.outputs.version }}
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/upload-artifact@v7
        with:
          name: mavergreen-cmake
          path: |
            dist/*.pkg
            dist/*.xml
  modern-smoke:
    runs-on: macos-26
    needs: [ver, build]
    steps:
      - uses: actions/checkout@v7
      - uses: actions/download-artifact@v8
        with:
          name: mavergreen-cmake
          path: dist
      - env:
          CMAKE_FULL_VERSION: ${{ needs.ver.outputs.version }}
        run: |
          set -eu
          [ "$(uname -m)" = arm64 ] && [ "$(arch)" = arm64 ] || { echo wrong architecture; exit 1; }
          sudo installer -pkg "dist/cmake-$CMAKE_FULL_VERSION.pkg" -target /
          sh tests/on-target.sh "$CMAKE_FULL_VERSION"
  publish:
    needs: [build, modern-smoke]
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
run() {
 rc=0
 sh "$checker" "$2" cmake tests/on-target.sh > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$1" ] || { cat "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$rc" "$1";exit 1; }
}
run 0 "$w/release.yml"
grep -q 'same-run artifact mavergreen-cmake' "$w/report"
for mutation in 's/path: dist/path: older/' \
                's/\[build, modern-smoke\]/[build]/' \
                's/          sudo installer/          echo installer/' \
                's/ = arm64 / = x86_64 /' \
                's/dist\/[*][.]pkg/!dist\/*.pkg/' \
                's/tests\/on-target.sh "\$CMAKE_FULL_VERSION"/tests\/on-target.sh "1.0"/';do
  sed "$mutation" "$w/release.yml" > "$w/mutated.yml"
  run 1 "$w/mutated.yml"
done
awk '/          path: dist$/ {print "          run-id: 123"} {print}' "$w/release.yml" > "$w/other-run.yml"
run 1 "$w/other-run.yml"
printf 'PASS: policy-modern-smoke-source\n'
