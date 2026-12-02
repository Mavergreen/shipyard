name: release

on:
  push:
    branches-ignore: ['renovate/**']
  pull_request:
    branches: [main]
  workflow_dispatch:
    inputs:
      local_release:
        description: "Publish a packaging-only .N+1 of the current Prospero release"
        type: boolean
        default: false
      reconcile:
        description: "Set by the nightly reconcile backstop"
        type: boolean
        default: false

permissions:
  contents: read

concurrency:
  group: >-
    release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  version-check:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.ver.outputs.version }}
      publish: ${{ steps.ver.outputs.publish }}
      mode: ${{ steps.ver.outputs.mode }}
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        env:
          GITHUB_EVENT_NAME: ${{ github.event_name }}
          LOCAL_RELEASE: ${{ inputs.local_release }}
          RECONCILE: ${{ inputs.reconcile }}
          GH_TOKEN: ${{ github.token }}
        run: |
          set -eu
          effective_local_release="$LOCAL_RELEASE"
          if [ "$RECONCILE" = true ]; then effective_local_release=true; fi
          mode="$(LOCAL_RELEASE="$effective_local_release" sh "$SHIPYARD_SCRIPTS/release-mode.sh")"
          full="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product prospero --mode "$mode")"
          rel=no
          case "$GITHUB_EVENT_NAME:$GITHUB_REF" in
            push:refs/heads/main|workflow_dispatch:*)
              rel="$(sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --shipping \
                --product prospero --sha "$GITHUB_SHA" --mode "$mode")"
              ;;
          esac
          if [ "$GITHUB_EVENT_NAME" = workflow_dispatch ] && [ "$LOCAL_RELEASE" = true ]; then rel=yes; fi
          if [ "$rel" = yes ] && [ "$RECONCILE" = true ]; then
            digest="$(sh "$SHIPYARD_SCRIPTS/release-state.sh")"
            answer="$(sh "$SHIPYARD_SCRIPTS/release-needed.sh" --digest "$digest" --version "$full")"
            echo "release-needed: $answer"
            [ "$answer" = PUBLISH ] || rel=no
          fi
          sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --product prospero --version "$full" \
            --sha "$GITHUB_SHA" --publishing "$rel" --mode "$mode"
          { echo "version=$full"; echo "publish=$rel"; echo "mode=$mode"; } >> "$GITHUB_OUTPUT"

  build:
    needs: version-check
    runs-on: ubuntu-latest
    timeout-minutes: 120
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - name: Build out of tree with a runner-local toolchain
        run: |
          echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
          echo "MAVERGREEN_CLANG22_CACHE=$RUNNER_TEMP/mavergreen-clang22" >> "$GITHUB_ENV"
      - name: Install the package-inspection tool
        run: command -v cpio || { sudo apt-get update -qq && sudo apt-get install -y -qq cpio; }
      - name: Pin the resolved package version
        run: printf '%s\n' "${{ needs.version-check.outputs.version }}" > VERSION
      - name: Record the pre-build tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
      - name: Build and test Prospero
        run: |
          set -eu
          app="$(sh build/build.sh)"
          [ -x "$app/Contents/MacOS/prospero" ] || { echo "::error::build.sh did not print a Prospero app"; exit 1; }
          echo "APP=$app" >> "$GITHUB_ENV"
      - name: Stage cross-built tests for Mavericks
        run: |
          set -eu
          staged="$(sh build/stage-cross-tests.sh "$(dirname "$APP")" "$RUNNER_TEMP/prospero-cross-tests")"
          tar -cf "$RUNNER_TEMP/prospero-cross-tests.tar" -C "$(dirname "$staged")" "$(basename "$staged")"
      - name: Build the updater
        run: |
          set -eu
          updater="$(sh build/build-updater.sh "${{ needs.version-check.outputs.version }}")"
          [ -x "$updater/Contents/MacOS/prospero-updater" ] || { echo "::error::no updater executable"; exit 1; }
          echo "UPDATER=$updater" >> "$GITHUB_ENV"
      - name: Package Prospero
        run: |
          set -eu
          pkg="$(sh packaging/build-pkg.sh "$UPDATER" "$APP" "${{ needs.version-check.outputs.version }}" dist)"
          [ -f "$pkg" ] || { echo "::error::build-pkg.sh did not print a package"; exit 1; }
      - name: Run the repository tests
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
      - name: Ingredient pins are declared
        run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh"
      - name: Release notes
        run: |
          set -eu
          V="${{ needs.version-check.outputs.version }}"
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$V" --version "$V" \
            --product Prospero --min-os 10.9.5 --out dist/RELEASE_NOTES.md
          digest="$(sh "$SHIPYARD_SCRIPTS/release-state.sh")"
          sh "$SHIPYARD_SCRIPTS/release-state-record.sh" --notes-file dist/RELEASE_NOTES.md --digest "$digest"
      - name: clang22 Mach-O readers
        run: |
          set -eu
          CL="$(sh build/fetch-clang22.sh)"
          { echo "LIPO=$CL/bin/llvm-lipo"; echo "OTOOL=$CL/bin/llvm-otool"; echo "NM=$CL/bin/llvm-nm"; } >> "$GITHUB_ENV"
      - name: Sign the package and write its feed
        if: needs.version-check.outputs.publish == 'yes'
        env:
          SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
          GH_TOKEN: ${{ github.token }}
        run: |
          set -eu
          printenv SPARKLE_PRIVATE_KEY | grep -q . || { echo "::error::SPARKLE_PRIVATE_KEY is unavailable"; exit 1; }
          V="${{ needs.version-check.outputs.version }}"
          sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product prospero --feed-dir dist \
            --channel-title "Prospero for Mavericks" --version "$V" \
            --pkg-url "https://github.com/${GITHUB_REPOSITORY}/releases/download/$V/prospero-$V.pkg" \
            --notes-file dist/RELEASE_NOTES.md --pkg "dist/prospero-$V.pkg" --min-os 10.9.5
      - name: Unsigned stand-in feed
        if: needs.version-check.outputs.publish != 'yes'
        run: sh "$SHIPYARD_SCRIPTS/stand-in-feeds.sh" dist "${{ needs.version-check.outputs.version }}"
      - name: Artifact conformance
        run: |
          set -eu
          facts="$(sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "${{ needs.version-check.outputs.version }}")"
          printf '%s\n' "$facts" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"
      - name: The feed is an upgrade
        if: needs.version-check.outputs.publish == 'yes'
        env:
          GH_TOKEN: ${{ github.token }}
        run: sh "$SHIPYARD_SCRIPTS/assert_appcast_upgradeable.sh" --appcast dist/prospero.xml --version "${{ needs.version-check.outputs.version }}"
      - uses: actions/upload-artifact@v7
        with:
          name: prospero
          if-no-files-found: error
          path: |
            dist/*.pkg
            dist/build-info-*.txt
            dist/RELEASE_NOTES.md
            dist/*.xml
      - uses: actions/upload-artifact@v7
        with:
          name: prospero-cross-tests
          if-no-files-found: error
          path: ${{ runner.temp }}/prospero-cross-tests.tar
      - name: The build did not modify the source tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"

  vm-test:
    needs: [version-check, build]
    if: github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository
    runs-on: ubuntu-latest
    timeout-minutes: 60
    permissions:
      contents: read
      packages: write
    steps:
      - uses: actions/checkout@v7
        with: { persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - uses: actions/download-artifact@v8
        with: { name: prospero, path: dist }
      - uses: actions/download-artifact@v8
        with: { name: prospero-cross-tests, path: cross-tests }
      - name: Unpack the cross-built tests
        run: tar -xf cross-tests/prospero-cross-tests.tar -C cross-tests
      - name: Fetch the pinned SDL3 package
        run: |
          set -eu
          SDLV="$(tr -d '[:space:]' < components/sdl3/version)"
          sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" sdl3 "$SDLV" "sdl3-$SDLV.pkg" dist
      - name: Install and launch Prospero on Mac OS X 10.9
        uses: Mavergreen/mavericks-vm@v1
        env:
          PROSPERO_FULL_VERSION: ${{ needs.version-check.outputs.version }}
        with:
          image-key: ${{ secrets.MAVERICKS_VM_KEY }}
          envs: PROSPERO_FULL_VERSION
          copyback: false
          aqua-session: true
          run: |
            set -eu
            sw_vers
            SDLV="$(tr -d '[:space:]' < components/sdl3/version)"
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

  scan:
    needs: [version-check, build]
    if: always() && needs.version-check.outputs.publish == 'yes'
    permissions: { actions: read, contents: read }
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with: { artifact: prospero }
    secrets: { SPARKLE_PRIVATE_KEY: "${{ secrets.SPARKLE_PRIVATE_KEY }}" }

  publish:
    needs: [version-check, build, vm-test, scan]
    if: needs.version-check.outputs.publish == 'yes'
    permissions: { contents: write }
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: "${{ needs.version-check.outputs.version }}"
      product: prospero
      release-mode: "${{ needs.version-check.outputs.mode }}"
      artifact: prospero

  retry:
    needs: [version-check, publish]
    if: always() && needs.publish.result == 'failure'
    permissions: { contents: read, actions: write }
    uses: Mavergreen/shipyard/.github/workflows/retry-release.yml@v1
    with: { version: "${{ needs.version-check.outputs.version }}" }

  required:
    name: required (release)
    if: always()
    needs: [version-check, build, vm-test, scan, publish, retry]
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with:
          needs: ${{ toJSON(needs) }}

