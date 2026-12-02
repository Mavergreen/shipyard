name: release

on:
  push:
    branches-ignore: ['renovate/**']
  pull_request:
    branches: [main]
  workflow_dispatch:
    inputs:
      local_release:
        description: "Publish a packaging-only .N+1 of the current SDL release"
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
          full="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product sdl3 --mode "$mode")"
          rel=no
          case "$GITHUB_EVENT_NAME:$GITHUB_REF" in
            push:refs/heads/main|workflow_dispatch:*)
              rel="$(sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --shipping \
                --product sdl3 --sha "$GITHUB_SHA" --mode "$mode")"
              ;;
          esac
          if [ "$GITHUB_EVENT_NAME" = workflow_dispatch ] && [ "$LOCAL_RELEASE" = true ]; then rel=yes; fi
          if [ "$rel" = yes ] && [ "$RECONCILE" = true ]; then
            digest="$(sh "$SHIPYARD_SCRIPTS/release-state.sh")"
            answer="$(sh "$SHIPYARD_SCRIPTS/release-needed.sh" --digest "$digest" --version "$full")"
            echo "release-needed: $answer"
            [ "$answer" = PUBLISH ] || rel=no
          fi
          sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --product sdl3 --version "$full" \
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
      - name: Build out of tree
        run: |
          echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
          echo "MAVERGREEN_CLANG22_CACHE=$RUNNER_TEMP/mavergreen-clang22" >> "$GITHUB_ENV"
      - name: Install the package-inspection tool
        run: command -v cpio || { sudo apt-get update -qq && sudo apt-get install -y -qq cpio; }
      - name: Pin the resolved package version
        run: printf '%s\n' "${{ needs.version-check.outputs.version }}" > VERSION
      - name: Record the pre-build tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
      - name: Cross-build SDL3 for Mavericks
        run: |
          set -eu
          prefix="$(sh build/build.sh)"
          [ -f "$prefix/lib/libSDL3.0.dylib" ] || { echo "::error::build.sh did not print an SDL3 prefix"; exit 1; }
          echo "PREFIX=$prefix" >> "$GITHUB_ENV"
      - name: Build the updater
        run: |
          set -eu
          app="$(sh build/build-updater.sh "${{ needs.version-check.outputs.version }}")"
          [ -x "$app/Contents/MacOS/sdl3-updater" ] || { echo "::error::no updater executable"; exit 1; }
          echo "APP=$app" >> "$GITHUB_ENV"
      - name: Package SDL3
        run: |
          set -eu
          pkg="$(sh packaging/build-pkg.sh "$APP" "$PREFIX" "${{ needs.version-check.outputs.version }}" dist)"
          [ -f "$pkg" ] || { echo "::error::build-pkg.sh did not print a package"; exit 1; }
          echo "PKG=$pkg" >> "$GITHUB_ENV"
      - name: Run the repository tests
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
      - name: Ingredient pins are declared
        run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh"
      - name: Release notes
        run: |
          set -eu
          V="${{ needs.version-check.outputs.version }}"
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$V" --version "$V" \
            --product SDL3 --min-os 10.9.5 --standalone "dist/sdl3-$V-macos-x86_64.tar.gz" \
            --out dist/RELEASE_NOTES.md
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
          sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product sdl3 --feed-dir dist \
            --channel-title "SDL3 for Mavericks" --version "$V" \
            --pkg-url "https://github.com/${GITHUB_REPOSITORY}/releases/download/$V/sdl3-$V.pkg" \
            --notes-file dist/RELEASE_NOTES.md --pkg "dist/sdl3-$V.pkg" --min-os 10.9.5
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
        run: sh "$SHIPYARD_SCRIPTS/assert_appcast_upgradeable.sh" --appcast dist/sdl3.xml --version "${{ needs.version-check.outputs.version }}"
      - name: Build the smoke program for the Mavericks VM
        run: |
          set -eu
          sh tests/smoke/build.sh "$PREFIX" "$RUNNER_TEMP/smoke/sdl3-mavericks-smoke"
          tar -cf "$RUNNER_TEMP/sdl3-smoke.tar" -C "$RUNNER_TEMP/smoke" sdl3-mavericks-smoke sdl2-mavericks-smoke
      - uses: actions/upload-artifact@v7
        with:
          name: sdl3
          if-no-files-found: error
          path: |
            dist/*.pkg
            dist/*-macos-*.tar.gz
            dist/build-info-*.txt
            dist/RELEASE_NOTES.md
            dist/*.xml
      - uses: actions/upload-artifact@v7
        with:
          name: sdl3-smoke
          if-no-files-found: error
          path: ${{ runner.temp }}/sdl3-smoke.tar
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
      - uses: actions/download-artifact@v8
        with: { name: sdl3, path: dist }
      - uses: actions/download-artifact@v8
        with: { name: sdl3-smoke, path: smoke }
      - name: Unpack the smoke program
        run: tar -xf smoke/sdl3-smoke.tar -C smoke
      - name: Install and exercise SDL3 on Mac OS X 10.9
        uses: Mavergreen/mavericks-vm@v1
        env:
          SDL3_FULL_VERSION: ${{ needs.version-check.outputs.version }}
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

  scan:
    needs: [version-check, build]
    if: always() && needs.version-check.outputs.publish == 'yes'
    permissions: { actions: read, contents: read }
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with: { artifact: sdl3 }
    secrets: { SPARKLE_PRIVATE_KEY: "${{ secrets.SPARKLE_PRIVATE_KEY }}" }

  publish:
    needs: [version-check, build, vm-test, scan]
    if: needs.version-check.outputs.publish == 'yes'
    permissions: { contents: write }
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: "${{ needs.version-check.outputs.version }}"
      product: sdl3
      release-mode: "${{ needs.version-check.outputs.mode }}"
      artifact: sdl3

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
