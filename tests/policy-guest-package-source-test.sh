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
cat > "$w/dual.yml" <<'YAML'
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
          name: sdl3
          path: dist/*.pkg
          if-no-files-found: error
      - run: |
          set -eu
          sh tests/smoke/build.sh "$PREFIX" "$RUNNER_TEMP/smoke/sdl3-mavericks-smoke"
          test -d "$RUNNER_TEMP/smoke" && test ! -L "$RUNNER_TEMP/smoke" || exit 1
          for probe in "$RUNNER_TEMP/smoke/sdl3-mavericks-smoke" "$RUNNER_TEMP/smoke/sdl2-mavericks-smoke"; do
            test -f "$probe" && test -x "$probe" && test ! -L "$probe" || exit 1
          done
      - uses: actions/upload-artifact@v7
        with:
          name: sdl3-smoke
          path: |
            ${{ runner.temp }}/smoke/sdl3-mavericks-smoke
            ${{ runner.temp }}/smoke/sdl2-mavericks-smoke
          if-no-files-found: error
  vm-test:
    if: github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository
    runs-on: ubuntu-latest
    needs: [ver, build]
    steps:
      - uses: actions/checkout@v7
        with: {persist-credentials: false}
      - uses: actions/download-artifact@v8
        with: {name: sdl3, path: dist}
      - uses: actions/download-artifact@v8
        with: {name: sdl3-smoke, path: smoke}
      - uses: Mavergreen/mavericks-vm@v1
        env:
          SDL3_FULL_VERSION: ${{ needs.ver.outputs.version }}
        with:
          image-key: ${{ secrets.MAVERICKS_VM_KEY }}
          envs: SDL3_FULL_VERSION
          copyback: false
          aqua-session: true
          run: |
            set -eu
            sw_vers
            sudo -n true || { echo "installer requires passwordless sudo"; exit 1; }
            if [ -x /usr/local/bin/mavergreen ] && [ -f /usr/local/mavergreen/sdl3/mavergreen.plist ]; then sudo /usr/local/bin/mavergreen uninstall sdl3; fi
            if pkgutil --pkg-info dev.mavergreen.sdl3 >/dev/null 2>&1; then sudo pkgutil --forget dev.mavergreen.sdl3; fi
            sudo installer -pkg "dist/sdl3-$SDL3_FULL_VERSION.pkg" -target /
            /usr/local/bin/mavergreen check
            chmod +x smoke/sdl3-mavericks-smoke smoke/sdl2-mavericks-smoke
            sh tests/on-target.sh "$SDL3_FULL_VERSION" smoke/sdl3-mavericks-smoke
            sh build/launch-updater.sh
  publish:
    needs: [ver, build, vm-test]
    if: needs.ver.outputs.publish == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      product: sdl3
      artifact: sdl3
YAML
run_dual() {
 label=$1;expected=$2;source=$3;status=0
 sh "$checker" --guest vm-test "$source" sdl3 tests/on-target.sh > "$w/report" 2> "$w/error" || status=$?
 [ "$status" = "$expected" ] || { cat "$w/error";printf 'FAIL: %s returned %s, want %s\n' "$label" "$status" "$expected";exit 1; }
}
run_dual valid-dual 0 "$w/dual.yml"
grep -q 'same-run smoke artifact sdl3-smoke' "$w/report"
reject_dual() {
 sed "$2" "$w/dual.yml" > "$w/mutated.yml"
 run_dual "$1" 1 "$w/mutated.yml"
}
reject_dual alternate-download 's/{name: sdl3-smoke, path: smoke}/{name: other-smoke, path: smoke}/'
reject_dual alternate-download-path 's/{name: sdl3-smoke, path: smoke}/{name: sdl3-smoke, path: alt}/'
reject_dual external-run 's/{name: sdl3-smoke, path: smoke}/{name: sdl3-smoke, path: smoke, run-id: 123}/'
reject_dual raw-download 's/{name: sdl3-smoke, path: smoke}/{name: sdl3-smoke, path: smoke, skip-decompress: true}/'
reject_dual altered-upload 's@runner.temp }}/smoke/sdl2-mavericks-smoke@runner.temp }}/smoke/*.tar@'
reject_dual missing-probe 's@runner.temp }}/smoke/sdl2-mavericks-smoke@runner.temp }}/smoke/sdl3-mavericks-smoke@'
reject_dual symlink-guard 's/test ! -L "$probe"/test -e "$probe"/'
reject_dual missing-upload-error '/name: sdl3-smoke/,$s/if-no-files-found: error/if-no-files-found: warn/'
reject_dual missing-aqua 's/aqua-session: true/aqua-session: false/'
reject_dual guest-skippable 's/^    if: github.event_name .*/    if: false/'
reject_dual wrong-probe 's@on-target.sh "$SDL3_FULL_VERSION" smoke/sdl3-mavericks-smoke@on-target.sh "$SDL3_FULL_VERSION" smoke/sdl2-mavericks-smoke@'
reject_dual alternate-publish-artifact 's/artifact: sdl3/artifact: other-package/'
reject_dual unconditional-publish "s/^    if: needs.ver.*/    if: always()/"
awk '/^      - uses: Mavergreen\/mavericks-vm@/ {print "      - run: tar -xf smoke/sdl3-smoke.tar -C smoke"} {print}' "$w/dual.yml" > "$w/raw-unpack.yml"
run_dual unchecked-tar 1 "$w/raw-unpack.yml"
awk '/^      - uses: Mavergreen\/mavericks-vm@/ {print "      - uses: actions/example@v1"} {print}' "$w/dual.yml" > "$w/extra-guest-step.yml"
run_dual extra-guest-step 1 "$w/extra-guest-step.yml"
awk '/^          done$/ {print;print "      - run: mutate-probes";next} {print}' "$w/dual.yml" > "$w/intervening-build-step.yml"
run_dual intervening-build-step 1 "$w/intervening-build-step.yml"
reject_dual linked-probe-directory 's/test ! -L "$RUNNER_TEMP\/smoke"/test -e "$RUNNER_TEMP\/smoke"/'
reject_dual mutable-checkout 's/persist-credentials: false/persist-credentials: true/'
printf 'PASS: policy-guest-package-source\n'
