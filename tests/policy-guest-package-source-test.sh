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
cat > "$w/cross-suite.yml" <<'YAML'
jobs:
  ver:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.version.outputs.version }}
      publish: ${{ steps.version.outputs.publish }}
  build:
    runs-on: ubuntu-latest
    needs: ver
    steps:
      - uses: actions/upload-artifact@v7
        with:
          name: prospero
          if-no-files-found: error
          path: dist/*.pkg
      - run: |
          set -eu
          sh build/stage-cross-tests.sh "$(dirname "$APP")" "$RUNNER_TEMP/prospero-cross-tests"
          sh "$SHIPYARD_SCRIPTS/policy/snapshot.sh" --tree --root "$RUNNER_TEMP/prospero-cross-tests" \
            --out "$RUNNER_TEMP/prospero-cross-tests.inputs.tsv"
      - uses: actions/upload-artifact@v7
        with:
          name: prospero-cross-tests
          if-no-files-found: error
          path: |
            ${{ runner.temp }}/prospero-cross-tests
            ${{ runner.temp }}/prospero-cross-tests.inputs.tsv
  vm-test:
    runs-on: ubuntu-latest
    needs: [ver, build]
    steps:
      - uses: actions/checkout@v7
        with: {persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - uses: actions/download-artifact@v8
        with: {name: prospero, path: dist}
      - uses: actions/download-artifact@v8
        with: {name: prospero-cross-tests, path: cross-download}
      - run: |
          set -eu
          mkdir cross-tests
          sh "$SHIPYARD_SCRIPTS/policy/restore-executable-tree.sh" cross-download/prospero-cross-tests \
            cross-download/prospero-cross-tests.inputs.tsv cross-tests/prospero-cross-tests \
            bin/prospero_test bin/prospero_fonttest bin/prospero-desktop-test bin/ariel_test bin/ariel_fuzzcheck
      - run: |
          set -eu
          SDLV="$(tr -d '[:space:]' < components/sdl3/version)"
          sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" sdl3 "$SDLV" "sdl3-$SDLV.pkg" dist
      - uses: Mavergreen/mavericks-vm@v1
        env:
          PROSPERO_FULL_VERSION: ${{ needs.ver.outputs.version }}
        with:
          image-key: ${{ secrets.MAVERICKS_VM_KEY }}
          envs: PROSPERO_FULL_VERSION
          copyback: false
          aqua-session: true
          run: |
            set -eu
            sw_vers
            SDLV="$(tr -d '[:space:]' < components/sdl3/version)"
            sh build/check-sdl3-companion.sh "$SDLV" dist/build-info-release.txt "dist/sdl3-$SDLV.pkg"
            sudo -n true || { echo "installer requires passwordless sudo"; exit 1; }
            if [ -x /usr/local/bin/mavergreen ]; then
              [ ! -f /usr/local/mavergreen/prospero/mavergreen.plist ] || sudo /usr/local/bin/mavergreen uninstall prospero
              [ ! -f /usr/local/mavergreen/sdl3/mavergreen.plist ] || sudo /usr/local/bin/mavergreen uninstall sdl3
            fi
            sudo installer -pkg "dist/sdl3-$SDLV.pkg" -target /
            sudo installer -pkg "dist/prospero-$PROSPERO_FULL_VERSION.pkg" -target /
            /usr/local/bin/mavergreen check
            sh tests/cross-on-target.sh cross-tests/prospero-cross-tests
            sh tests/on-target.sh "$PROSPERO_FULL_VERSION"
            sh build/launch-updater.sh
  publish:
    needs: [ver, build, vm-test]
    if: needs.ver.outputs.publish == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      product: prospero
      artifact: prospero
YAML
run_cross() {
 label=$1;expected=$2;source=$3;status=0
 sh "$checker" --guest vm-test "$source" prospero tests/on-target.sh > "$w/report" 2> "$w/error" || status=$?
 [ "$status" = "$expected" ] || { cat "$w/error";printf 'FAIL: %s returned %s, want %s\n' "$label" "$status" "$expected";exit 1; }
}
sed 's/cmake/prospero/g;s/CMAKE_FULL_VERSION/PROSPERO_FULL_VERSION/g' "$w/release.yml" > "$w/legacy-prospero.yml"
run_cross legacy-single-download 0 "$w/legacy-prospero.yml"
awk '/^      - uses: Mavergreen\/mavericks-vm@/ {print "      - run: unexpected-preparation"} {print}' "$w/legacy-prospero.yml" > "$w/unbound-single-download.yml"
run_cross unbound-legacy-preparation 1 "$w/unbound-single-download.yml"

run_cross exact-cross-suite 0 "$w/cross-suite.yml"
grep -q 'same-run smoke artifact prospero-cross-tests' "$w/report"
reject_cross() {
 sed "$2" "$w/cross-suite.yml" > "$w/mutated-cross.yml"
 run_cross "$1" 1 "$w/mutated-cross.yml"
}
reject_cross missing-producer-receipt '/runner.temp.*inputs.tsv/d'
reject_cross alternate-suite-download 's/path: cross-download/path: changed-download/'
reject_cross missing-probe-mode 's/ bin\/ariel_fuzzcheck$//'
reject_cross alternate-mode-receipt 's@cross-download/prospero-cross-tests.inputs.tsv cross-tests@cross-download/changed.tsv cross-tests@'
reject_cross alternate-companion-pin 's@< components/sdl3/version@< components/other/version@'
reject_cross wrong-companion-asset 's@"sdl3-\$SDLV.pkg" dist@"sdl3-other.pkg" dist@'
reject_cross missing-companion-check '/sh build\/check-sdl3-companion.sh/d'
reject_cross wrong-companion-receipt 's@dist/build-info-release.txt@dist/extra-build-info.txt@'
reject_cross wrong-companion-install 's@sudo installer -pkg "dist/sdl3-\$SDLV.pkg"@sudo installer -pkg "dist/other.pkg"@'
reject_cross wrong-fixture-route 's@sh tests/cross-on-target.sh cross-tests/prospero-cross-tests@sh tests/cross-on-target.sh other@'
reject_cross missing-application-test '/sh tests\/on-target.sh "\$PROSPERO_FULL_VERSION"/d'
printf 'PASS: policy-guest-package-source\n'
