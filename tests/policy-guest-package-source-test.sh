#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/package-smoke-source.sh -- bind a versioned current-run package and its required Mavericks guest install.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/guest-package-source-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
checker=$here/scripts/policy/workflow/package-smoke-source.sh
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
          path: dist/*.pkg
  vm-test:
    runs-on: ubuntu-latest
    needs: [ver, build]
    steps:
      - uses: actions/checkout@v7
      - uses: actions/download-artifact@v8
        with:
          name: mavergreen-cmake
          path: dist
      - uses: Mavergreen/mavericks-vm@v1
        env:
          CMAKE_FULL_VERSION: ${{ needs.ver.outputs.version }}
        with:
          envs: CMAKE_FULL_VERSION
          run: |
            set -eu
            sw_vers
            sudo -n true || { echo "installer needs root"; exit 1; }
            sudo installer -pkg "dist/cmake-$CMAKE_FULL_VERSION.pkg" -target /
            sh tests/on-target.sh "$CMAKE_FULL_VERSION"
  publish:
    needs: [build, vm-test]
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
run() {
 status=0
 sh "$checker" --guest vm-test "$2" cmake tests/on-target.sh > "$w/report" 2> "$w/error" || status=$?
 [ "$status" = "$1" ] || { cat "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$status" "$1";exit 1; }
}
run 0 "$w/release.yml"
grep -q 'same-run artifact mavergreen-cmake' "$w/report"
for mutation in 's/envs: CMAKE_FULL_VERSION/envs: OTHER_VERSION/' \
                's/Mavergreen\/mavericks-vm@v1/other\/workflow@v1/' \
                's/\[build, vm-test\]/[build]/' \
                's/-target \//-target \/tmp/' \
                's/          run: |/          prepare: |/';do
 sed "$mutation" "$w/release.yml" > "$w/mutated.yml"
 run 1 "$w/mutated.yml"
done
printf 'PASS: policy-guest-package-source\n'
