#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/pin-bot-token-separated.md -- read-only pin calculation and scoped App checkout use different jobs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
model=$here/scripts/policy/workflow/model.sh
w=$(mktemp -d "${TMPDIR:-/tmp}/pin-bot-token.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/pins-bot.yml" <<'YAML'
name: pins-bot
on:
  push:
    branches: ['renovate/**']
permissions: {}
jobs:
  pins:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    outputs:
      pins: ${{ steps.pin.outputs.pins }}
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: pin
        run: |
          set -eu
          pins="$(sh scripts/pins-bot.sh fill origin/main)"
          echo "pins=$pins" >> "$GITHUB_OUTPUT"
  push:
    needs: pins
    if: needs.pins.outputs.pins != ''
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
      - env:
          PINS: ${{ needs.pins.outputs.pins }}
          BRANCH: ${{ github.ref_name }}
        run: |
          set -eu
          applied="$(sh scripts/pins-bot.sh apply $PINS)"
          [ "$applied" = changed ] || { echo "pins.env already holds them"; exit 0; }
          git commit -m 'record checked pins' pins.env
          git push origin "HEAD:refs/heads/$BRANCH"
YAML
sh "$model" pin-bot-token --workflow "$w/pins-bot.yml" > "$w/pass"
sh "$here/scripts/policy/format.sh" validate "$w/pass"
awk -F '\t' '$1=="result" && $2=="pin-bot-token-separated" && $3=="pass" {found++} END{exit found!=1}' "$w/pass"
# spec: scripts/policy/explain/pin-bot-token-separated.md -- refuse broad authority, injection points and unbound data routes.
for mutation in writer-permissions persisted-fetch checkout-token writer-fetch missing-needs shared-runner;do
 case "$mutation" in
  writer-permissions) sed 's/permission-contents: write/permission-contents: write\
          permission-actions: write/' "$w/pins-bot.yml" > "$w/change";;
  persisted-fetch) sed 's/persist-credentials: false/persist-credentials: true/' "$w/pins-bot.yml" > "$w/change";;
  checkout-token) sed 's/steps.app.outputs.token/github.token/' "$w/pins-bot.yml" > "$w/change";;
  writer-fetch) sed 's/^          git commit/          sh scripts\/pin-source-tarballs.sh\
&/' "$w/pins-bot.yml" > "$w/change";;
  shared-runner) sed 's/runs-on: ubuntu-latest/runs-on: self-hosted/' "$w/pins-bot.yml" > "$w/change";;
  missing-needs) sed '/^    needs: pins$/d' "$w/pins-bot.yml" > "$w/change";;
 esac
 status=0;sh "$model" pin-bot-token --workflow "$w/change" > "$w/fail" || status=$?
 [ "$status" = 1 ] || { printf 'unexpected status %s for %s\n' "$status" "$mutation";exit 1; }
 awk -F '\t' '$1=="result" && $2=="pin-bot-token-separated" && $3=="fail" {found++} END{exit found!=1}' "$w/fail"
done
printf '%s\n' 'ok - separate pins calculation and scoped App token jobs'
