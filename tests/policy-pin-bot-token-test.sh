#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/pin-bot-token-separated.md -- read-only pin calculation and scoped App checkout use different jobs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
scripts="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}"
model=$scripts/policy/workflow/model.sh
w=$(mktemp -d "${TMPDIR:-/tmp}/pin-bot-token.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish the verified source-bound token-separation scope.
sh "$scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="pin-bot-token-separated" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: pin-bot-token-separated is absent from implemented policy coverage'
 exit 1
}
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
sh "$scripts/policy/format.sh" validate "$w/pass"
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
# spec: tests/fixtures/policy/pin-bot -- the real Swift App workflow and the tracked apply implementation share one source snapshot.
repo=$w/swift
fixture=$here/tests/fixtures/policy/pin-bot
mkdir -p "$repo/.github/workflows" "$repo/scripts"
git -C "$repo" init -q
git -C "$repo" remote add origin https://github.com/Mavergreen/swift.git
cp "$fixture/swift.workflow" "$repo/.github/workflows/pins-bot.yml"
cp "$fixture/swift-writer.source" "$repo/scripts/pins-bot.sh"
printf 'SWIFT_TARBALL_SHA256="%064d"\n' 0 > "$repo/pins.env"
git -C "$repo" add .
root_check() {
 name=$1;want=$2;verdict=$3;status=0
 sh "$model" pin-bot-token --root "$repo" > "$w/$name" || status=$?
 [ "$status" = "$want" ] || { echo "FAIL: $name returned $status, expected $want";cat "$w/$name";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/$name"
 awk -F '\t' -v verdict="$verdict" '
  $1=="result" && $2=="pin-bot-token-separated" && $3==verdict {n++}
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  END{exit !(n==1 && authority==1)}
 ' "$w/$name"
}
root_check source-bound-writer 0 pass
awk -F '\t' '
 $1=="identity" && $2=="source-snapshot-sha256" && length($3)==64 {source++}
 $1=="identity" && $2=="writer-source-sha256" && $3=="15caa0c115ee0a8199a0e4bf8269003a00dfb08597c5f3cfc5e20e266b13ea07" {writer++}
 END{exit !(source==1 && writer==1)}
' "$w/source-bound-writer"
printf '\nexit 99\n' >> "$repo/scripts/pins-bot.sh"
root_check substituted-writer 2 blocked
cp "$fixture/swift-writer.source" "$repo/scripts/pins-bot.sh"
sed 's/persist-credentials: false/persist-credentials: true/' "$fixture/swift.workflow" > "$repo/.github/workflows/pins-bot.yml"
root_check credentialed-fetch 1 fail
cp "$fixture/swift.workflow" "$repo/.github/workflows/pins-bot.yml"
mv "$repo/pins.env" "$repo/pins-data.env"
ln -s pins-data.env "$repo/pins.env"
git -C "$repo" add -A
root_check linked-pins 2 blocked
printf '%s\n' 'PASS: policy-pin-bot-token separate pins calculation and scoped App token jobs'
