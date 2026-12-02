name: release

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]
  workflow_dispatch:
    inputs:
      repackage:
        description: "Publish a packaging-only .N+1 even though this declared state is released"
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
    timeout-minutes: 10
    outputs:
      ver: ${{ steps.ver.outputs.ver }}
      publish: ${{ steps.ver.outputs.publish }}
      mode: ${{ steps.ver.outputs.mode }}
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - name: Derive and check the version and publish decision
        id: ver
        env:
          REPACKAGE: ${{ inputs.repackage }}
          GH_TOKEN: ${{ github.token }}
        run: |
          set -eu
          mode="$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")"
          ver="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product claude-code --mode "$mode")"
          pub=no
          if [ "$GITHUB_EVENT_NAME" = workflow_dispatch ] && [ "$GITHUB_REF" = refs/heads/main ]; then
            if [ "$REPACKAGE" = true ]; then
              pub=yes
            else
              digest="$(sh "$SHIPYARD_SCRIPTS/release-state.sh")"
              answer="$(sh "$SHIPYARD_SCRIPTS/release-needed.sh" --digest "$digest" --version "$ver")"
              echo "release-needed: $answer"
              if [ "$answer" = PUBLISH ]; then pub=yes; fi
            fi
          fi
          sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --product claude-code --version "$ver" \
            --sha "$GITHUB_SHA" --mode "$mode" --publishing "$pub"
          { echo "ver=$ver"; echo "publish=$pub"; echo "mode=$mode"; } >> "$GITHUB_OUTPUT"

  build:
    needs: [version-check]
    runs-on: ubuntu-latest
    timeout-minutes: 45
    outputs:
      ver: ${{ steps.ver.outputs.ver }}
      publish: ${{ steps.ver.outputs.publish }}
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
          persist-credentials: false

      - name: Install mavericks-shipyard
        uses: Mavergreen/shipyard/.github/actions/install@v1

      - name: Record the toolchain
        run: |
          uname -a
          echo "SOURCE_DATE_EPOCH=$(git log -1 --format=%ct)" >> "$GITHUB_ENV"

      - name: Record the pre-build tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record

      - name: Use the checked version
        id: ver
        run: |
          printf '%s\n' "${{ needs.version-check.outputs.ver }}" > VERSION
          { echo "ver=${{ needs.version-check.outputs.ver }}"; echo "publish=${{ needs.version-check.outputs.publish }}"; } >> "$GITHUB_OUTPUT"

      - name: Configure (x86_64, pinned 10.9 SDK, with the updater)
        run: shipyard-cmake --preset x86_64 -DCLAUDE_CODE_BUILD_UPDATER=ON

      - name: Build + compat guard
        run: shipyard-cmake --build --preset x86_64

      - name: Run the repo's tests
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" --strict-host

      - name: Locate the build
        run: echo "BUILD=${MAVERICKS_BUILD_ROOT:-${TMPDIR:-/tmp}/mm-build}/$(basename "$PWD")-x86_64" >> "$GITHUB_ENV"

      - name: Package the .pkg
        run: sh packaging/build-pkg.sh "$BUILD" "${{ steps.ver.outputs.ver }}" "$BUILD/dist/claude-code-${{ steps.ver.outputs.ver }}.pkg"

      - name: The package carries the launcher, the updater and the pinned drydock
        run: |
          set -eu
          mkdir -p "$BUILD/drydock"
          sh packaging/fetch-drydock.sh "$(cat components/drydock/version)" "$BUILD/drydock"
          sh packaging/verify-pkg.sh "$BUILD/dist/claude-code-${{ steps.ver.outputs.ver }}.pkg" "$BUILD/drydock/drydock-macho-rewrite"

      - name: Ship the one-command installer
        run: cp packaging/install.sh "$BUILD/dist/install.sh"

      - name: Release notes
        run: |
          set -eu
          VER="${{ steps.ver.outputs.ver }}"
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$VER" --version "$VER" \
            --product "Claude Code" --min-os 10.9.5 --out "$BUILD/dist/RELEASE_NOTES.md"
      - name: Record the declared state in the notes
        if: steps.ver.outputs.publish == 'yes'
        run: |
          set -eu
          digest="$(sh "$SHIPYARD_SCRIPTS/release-state.sh")"
          sh "$SHIPYARD_SCRIPTS/release-state-record.sh" --notes-file "$BUILD/dist/RELEASE_NOTES.md" --digest "$digest"
      - name: Unsigned stand-in feeds (never published)
        if: steps.ver.outputs.publish != 'yes'
        run: sh "$SHIPYARD_SCRIPTS/stand-in-feeds.sh" "$BUILD/dist" "${{ steps.ver.outputs.ver }}"

      - name: EdDSA-sign the .pkg + write claude-code.xml
        if: steps.ver.outputs.publish == 'yes'
        env:
          SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
          GH_TOKEN: ${{ github.token }}
        run: |
          set -eu
          printenv SPARKLE_PRIVATE_KEY | grep -q . || { echo "::error::SPARKLE_PRIVATE_KEY secret not set"; exit 1; }
          VER="${{ steps.ver.outputs.ver }}"
          PKG="$BUILD/dist/claude-code-$VER.pkg"
          sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" \
            --product claude-code --feed-dir "$BUILD/dist" \
            --channel-title "Claude Code for Mavericks" --version "$VER" \
            --pkg-url "https://github.com/${GITHUB_REPOSITORY}/releases/download/$VER/$(basename "$PKG")" \
            --notes-file "$BUILD/dist/RELEASE_NOTES.md" --pkg "$PKG" --min-os 10.9.5

      - name: Artifact conformance
        run: |
          sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" "$BUILD/dist" "${{ steps.ver.outputs.ver }}" \
            | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"

      - name: The feed is an upgrade on its line
        if: steps.ver.outputs.publish == 'yes'
        run: |
          set -eu
          sh "$SHIPYARD_SCRIPTS/assert_appcast_upgradeable.sh" --appcast "$BUILD/dist/claude-code.xml" \
            --version "${{ steps.ver.outputs.ver }}" --tag-glob '[0-9]*.[0-9]*'

      - name: The build must not have written into the source tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"

      - uses: actions/upload-artifact@v7
        with:
          name: claude-code
          path: ${{ env.BUILD }}/dist/*

  on-mavericks:
    needs: [build]
    if: github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository
    permissions:
      contents: read
      packages: write
    uses: ./.github/workflows/on-mavericks.yml
    with:
      artifact: claude-code
    secrets:
      MAVERICKS_VM_KEY: ${{ secrets.MAVERICKS_VM_KEY }}
      ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}

  scan:
    needs: [build]
    if: always() && (needs.build.outputs.publish == 'yes')
    permissions:
      actions: read
      contents: read
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with:
      artifact: claude-code
    secrets:
      SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}

  publish:
    needs: [version-check, build, scan, on-mavericks]
    if: needs.build.outputs.publish == 'yes'
    permissions:
      contents: write
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: ${{ needs.build.outputs.ver }}
      product: claude-code
      release-mode: ${{ needs.version-check.outputs.mode }}
      artifact: claude-code
