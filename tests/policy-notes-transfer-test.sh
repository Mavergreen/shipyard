#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/notes-generator-only.md -- bind the same generator output to the selected upload and required publisher body.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}/policy"
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-transfer.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/source
mkdir -p "$repo/.github/workflows" "$repo/scripts"
git -C "$repo" init -q
entry=.github/workflows/release.yml
caller=$repo/$entry
publisher=$repo/.github/workflows/publish-release.yml
base=$here/$entry
shared=$here/.github/workflows/publish-release.yml
cp "$base" "$caller"
cp "$shared" "$publisher"
for helper in gen_appcast.sh sign_and_appcast.sh assert_appcast_upgradeable.sh artifact-facts.sh check-artifact-conformance.sh assert-tree-clean.sh;do
  cp "$here/scripts/$helper" "$repo/scripts/$helper"
done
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
sed 's@/release-notes.sh@/release-notes-file.sh@' "$base" > "$caller"
check legacy-wrapper 1 fail 'one earlier direct notes generator'
# spec: scripts/policy/workflow/notes-preservation.sh -- a legacy wrapper added between the direct generator and the upload has no approved preservation proof.
awk '/- name: The build must not have written into the source tree$/ {
  print "      - run: sh scripts/release-notes-file.sh"
} {print}' "$base" > "$caller"
check mixed-legacy 2 blocked 'could replace'
sed 's@./.github/workflows/publish-release.yml@./.github/workflows/unresolved.yml@' "$base" > "$caller"
check unresolved-publisher 2 blocked 'one identifiable shared publisher'
awk '/- name: The build must not have written into the source tree$/ {print "      - run: cp release-notes/README.md dist/RELEASE_NOTES.md"} {print}' "$base" > "$caller"
check replaced-after-generator 2 blocked 'could replace'
awk '/- name: The build must not have written into the source tree$/ {print "      - run: printf replacement > dist/RELEASE_NOTES.md"} {print}' "$base" > "$caller"
check redirected-after-generator 1 fail 'rewrites'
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
check moving-publisher 2 blocked 'publisher source is unresolved'
cp "$base" "$caller"
awk '{print} /name: \$\{\{ inputs.artifact \}\}/ {print "          run-id: 31415"}' "$shared" > "$publisher"
check different-run 1 fail 'from this run'
awk '{print} /^          path: [.]final-byte-replay$/ {print "          run-id: 31415"}' "$shared" > "$publisher"
check different-replay-run 1 fail 'shared publisher'
sed 's/body_path: dist/body_path: other/' "$shared" > "$publisher"
check mismatched-body 1 fail 'shared publisher'
awk '{print} /body_path:/ {print "          generate_release_notes: true"}' "$shared" > "$publisher"
check generated-by-provider 1 fail 'shared publisher'
# spec: scripts/templates/scaffold-port-release.yml.in -- the source port uses one runner-temporary directory for notes and the selected archive.
cp "$shared" "$publisher"
sed 's/@port@/fixture-port/g;s/@display@/Fixture Port/g' "$here/scripts/templates/scaffold-port-release.yml.in" > "$w/generated"
sed -e 's|Mavergreen/shipyard/\.github/workflows/publish-release.yml@v1|./.github/workflows/publish-release.yml|' \
  -e 's|sh "[$]SHIPYARD_SCRIPTS/assert-tree-clean.sh"$|sh scripts/assert-tree-clean.sh|' \
  "$w/generated" > "$w/generated-local"
cp "$w/generated-local" "$caller"
check runner-temp 0 pass '$RUNNER_TEMP/dist/RELEASE_NOTES.md'
sed "s/outputs.publishing == 'yes'/outputs.publishing == 'true'/g" "$w/generated-local" > "$caller"
check true-publisher-guard 0 pass '$RUNNER_TEMP/dist/RELEASE_NOTES.md'
sed "s/^    if: needs.version-check.outputs.publishing == 'yes'$/& \&\& github.ref == 'refs\/heads\/main'/" "$w/generated-local" > "$caller"
check unsupported-publisher-guard 2 blocked 'publisher success condition is unresolved'
sed 's|sh scripts/assert-tree-clean.sh$|sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"|' "$w/generated-local" > "$caller"
check runner-temp-unbound-guard 2 blocked 'could replace'
sed 's|runner.temp }}/dist/|runner.temp }}/other/|' "$w/generated-local" > "$caller"
check runner-temp-wrong-root 1 fail 'does not contain'
sed 's|[$]{{ runner.temp }}|$RUNNER_TEMP|' "$w/generated-local" > "$caller"
check runner-temp-upload-shell-syntax 2 blocked 'unsupported nonliteral upload path'
awk '/^jobs:/ {print "env:"; print "  RUNNER_TEMP: /wrong"} {print}' "$w/generated-local" > "$caller"
check runner-temp-env-shadow 2 blocked 'shadowed'
sed "s|\"[$]RUNNER_TEMP/dist/RELEASE_NOTES.md\"|'\$RUNNER_TEMP/dist/RELEASE_NOTES.md'|" "$w/generated-local" > "$caller"
check runner-temp-quoted-dollar 2 blocked 'unbound shell flow'
sed "s/        if: needs.version-check.outputs.publishing == 'yes'/        if: needs.version-check.outputs.publishing == 'no'/" "$w/generated-local" > "$caller"
check runner-temp-guard 1 fail 'generator'
cp "$w/generated" "$caller"
check runner-temp-moving 2 blocked '$RUNNER_TEMP/dist/RELEASE_NOTES.md'
sh "$policy/../policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="notes-generator-only" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry"
printf 'PASS: policy-notes-transfer\n'
