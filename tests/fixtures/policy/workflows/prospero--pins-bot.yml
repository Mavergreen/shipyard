name: pins-bot

# platform: Renovate selects a tag, while the read-only job verifies GitHub's generated archive and computes its digest.
# platform: The narrowly scoped GitHub App token writes only the checked pin and starts the branch build.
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
      changed: ${{ steps.pin.outputs.changed }}
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - id: pin
        name: Verify the Prospero tag archive and compute its SHA-256
        run: |
          set -eu
          version="$(tr -d '[:space:]' < UPSTREAM_VERSION)"
          case "$version" in *[!0-9.]*|'') echo "::error::invalid UPSTREAM_VERSION"; exit 1 ;; esac
          asset="prospero-v$version.tar.gz"
          curl -fL "https://github.com/skeeto/prospero/archive/refs/tags/v$version.tar.gz" -o "$RUNNER_TEMP/$asset"
          tar -tzf "$RUNNER_TEMP/$asset" | grep -q "^prospero-$version/CMakeLists.txt$"
          sha="$(sha256sum "$RUNNER_TEMP/$asset" | cut -d' ' -f1)"
          echo "sha256=$sha" >> "$GITHUB_OUTPUT"
          if [ "$sha" = "$(tr -d '[:space:]' < components/prospero/sha256)" ]; then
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
          BRANCH: ${{ github.ref_name }}
        run: |
          set -eu
          case "$SHA256" in *[!0-9a-f]*|'') echo "::error::invalid SHA-256"; exit 1 ;; esac
          [ "${#SHA256}" -eq 64 ] || { echo "::error::invalid SHA-256 length"; exit 1; }
          printf '%s\n' "$SHA256" > components/prospero/sha256
          git add components/prospero/sha256
          git diff --cached --quiet && { echo "checksum already current"; exit 0; }
          git -c user.name='mavergreen-pins-bot[bot]' -c user.email='342268518+mavergreen-pins-bot[bot]@users.noreply.github.com' \
            commit -q -m "chore(pins): verified Prospero source checksum" components/prospero/sha256
          git push origin "HEAD:refs/heads/$BRANCH"

