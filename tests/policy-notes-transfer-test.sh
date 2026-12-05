#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/notes-generator-only.md -- bind the same generator output to the selected upload and required publisher body.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}/policy"
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-transfer.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/source
mkdir -p "$repo/.github/workflows"
git -C "$repo" init -q
entry=.github/workflows/release.yml
caller=$repo/$entry
publisher=$repo/.github/workflows/publish-release.yml
base=$here/$entry
shared=$here/.github/workflows/publish-release.yml
cp "$base" "$caller"
cp "$shared" "$publisher"
check() {
  label=$1; expected_status=$2; expected_verdict=$3; expected_detail=$4
  git -C "$repo" add -A
  status=0
  sh "$policy/workflow/model.sh" notes-transfer --root "$repo" --entry "$entry" --out "$w/$label" || status=$?
  if [ "$status" != "$expected_status" ] || [ ! -s "$w/$label" ]; then
    printf 'FAIL: %s returned %s, expected %s\n' "$label" "$status" "$expected_status" >&2
    if [ -f "$w/$label" ]; then cat "$w/$label" >&2; fi
    exit 1
  fi
  sh "$policy/format.sh" validate "$w/$label"
  awk -F '\t' -v verdict="$expected_verdict" -v detail="$expected_detail" '
    $1=="result" && $2=="notes-generator-only" && $3==verdict && index($5,detail) {found++}
    END{exit found!=1}
  ' "$w/$label" || { cat "$w/$label" >&2; exit 1; }
}
check real 0 pass 'build'
sed 's/name: shipyard-dist/name: other-dist/' "$base" > "$caller"
check wrong-artifact 1 fail 'one selected upload'
sed 's|path: dist$|path: dist/another|' "$base" > "$caller"
check wrong-path 1 fail 'does not contain'
sed 's/needs: \[version-check, build, linux, scan\]/needs: [version-check, linux, scan]/' "$base" > "$caller"
check no-dependency 1 fail 'successful dependency'
awk '{print} /artifact: shipyard-dist/ && ++seen==2 {print "      notes-file: wrong.md"}' "$base" > "$caller"
check wrong-notes 1 fail 'does not match'
awk '{print} /uses: actions\/upload-artifact/ {print "        continue-on-error: true"}' "$base" > "$caller"
check tolerated-upload 1 fail 'must succeed'
awk '/- name: Release notes$/ {notes=1} {print} notes && /set -eu$/ {print "          cd ..";notes=0}' "$base" > "$caller"
check changed-directory 2 blocked 'unbound shell flow'
sed 's|uses: \./\.github/workflows/publish-release\.yml$|uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|' "$base" > "$caller"
check moving-publisher 2 blocked 'unresolved publisher'
cp "$base" "$caller"
awk '{print} /name: \$\{\{ inputs.artifact \}\}/ {print "          run-id: 31415"}' "$shared" > "$publisher"
check different-run 1 fail 'from this run'
sed 's/body_path: dist/body_path: other/' "$shared" > "$publisher"
check mismatched-body 1 fail 'shared publisher'
printf 'PASS: policy-notes-transfer\n'
