name: pins-bot

# platform: Renovate can select a release but cannot verify and write its asset checksum; the read-only job computes SDL's and sdl2-compat's.
# platform: A narrowly scoped GitHub App token writes that pin because a GITHUB_TOKEN push starts no release workflow.
on:
  push:
    branches: ['renovate/**']

permissions: {}

concurrency:
  group: pins-bot-${{ github.ref }}${{ github.actor == 'mavergreen-pins-bot[bot]' && format('-{0}', github.run_id) || '' }}
  cancel-in-progress: true

jobs:
  pins:
    if: github.actor != 'mavergreen-pins-bot[bot]'
    runs-on: ubuntu-latest
    permissions:
      contents: read
    outputs:
      sha256: ${{ steps.pin.outputs.sha256 }}
      compat_sha256: ${{ steps.pin.outputs.compat_sha256 }}
      changed: ${{ steps.pin.outputs.changed }}
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - id: pin
        name: Verify the SDL and sdl2-compat release assets and compute their SHA-256s
        run: |
          set -eu
          version="$(tr -d '[:space:]' < UPSTREAM_VERSION)"
          case "$version" in *[!0-9.]*|'') echo "::error::invalid UPSTREAM_VERSION"; exit 1 ;; esac
          asset="SDL3-$version.tar.gz"
          curl -fL "https://github.com/libsdl-org/SDL/releases/download/release-$version/$asset" -o "$RUNNER_TEMP/$asset"
          tar -tzf "$RUNNER_TEMP/$asset" | grep -q "^SDL3-$version/include/SDL3/SDL.h$"
          sha="$(sha256sum "$RUNNER_TEMP/$asset" | cut -d' ' -f1)"
          echo "sha256=$sha" >> "$GITHUB_OUTPUT"
          cv="$(tr -d '[:space:]' < components/sdl2-compat/version)"
          case "$cv" in *[!0-9.]*|'') echo "::error::invalid components/sdl2-compat/version"; exit 1 ;; esac
          casset="sdl2-compat-$cv.tar.gz"
          curl -fL "https://github.com/libsdl-org/sdl2-compat/releases/download/release-$cv/$casset" -o "$RUNNER_TEMP/$casset"
          tar -tzf "$RUNNER_TEMP/$casset" | grep -q "^sdl2-compat-$cv/src/sdl2_compat.c$"
          csha="$(sha256sum "$RUNNER_TEMP/$casset" | cut -d' ' -f1)"
          echo "compat_sha256=$csha" >> "$GITHUB_OUTPUT"
          if [ "$sha" = "$(tr -d '[:space:]' < components/sdl/sha256)" ] &&
             [ "$csha" = "$(tr -d '[:space:]' < components/sdl2-compat/sha256)" ]; then
            echo "changed=false" >> "$GITHUB_OUTPUT"
          else
            echo "changed=true" >> "$GITHUB_OUTPUT"
          fi

  push:
    needs: pins
    if: needs.pins.outputs.changed == 'true'
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - id: app
        uses: actions/create-github-app-token@v3
        with:
          client-id: ${{ vars.PINS_BOT_CLIENT_ID }}
          private-key: ${{ secrets.PINS_BOT_PRIVATE_KEY }}
          permission-contents: write
      - uses: actions/checkout@v7
        with:
          token: ${{ steps.app.outputs.token }}
      - name: Commit the verified checksum to the Renovate branch
        env:
          SHA256: ${{ needs.pins.outputs.sha256 }}
          COMPAT_SHA256: ${{ needs.pins.outputs.compat_sha256 }}
          BRANCH: ${{ github.ref_name }}
        run: |
          set -eu
          for v in "$SHA256" "$COMPAT_SHA256"; do
            case "$v" in *[!0-9a-f]*|'') echo "::error::invalid SHA-256"; exit 1 ;; esac
            [ "${#v}" -eq 64 ] || { echo "::error::invalid SHA-256 length"; exit 1; }
          done
          printf '%s\n' "$SHA256" > components/sdl/sha256
          printf '%s\n' "$COMPAT_SHA256" > components/sdl2-compat/sha256
          git add components/sdl/sha256 components/sdl2-compat/sha256
          git diff --cached --quiet && { echo "checksum already current"; exit 0; }
          git -c user.name='mavergreen-pins-bot[bot]' -c user.email='342268518+mavergreen-pins-bot[bot]@users.noreply.github.com' \
            commit -q -m "chore(pins): verified release checksums" components/sdl/sha256 components/sdl2-compat/sha256
          git push origin "HEAD:refs/heads/$BRANCH"
