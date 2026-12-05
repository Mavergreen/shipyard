#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/ingredient-changes-reported.md -- bind generated notes to the appcast and shared release body.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}/policy"
w=$(mktemp -d "${TMPDIR:-/tmp}/ingredient-notes-route.XXXXXX");trap 'rm -rf "$w"' EXIT
repo=$w/source
git init -q "$repo"
entry=.github/workflows/release.yml
publisher=.github/workflows/publish-release.yml
mkdir -p "$repo/.github/workflows" "$repo/scripts"
cp "$here/$publisher" "$repo/$publisher"
cp "$here/$entry" "$w/caller"
for helper in gen_appcast.sh sign_and_appcast.sh assert_appcast_upgradeable.sh artifact-facts.sh check-artifact-conformance.sh assert-tree-clean.sh;do
 cp "$here/scripts/$helper" "$repo/scripts/$helper"
done
check() {
 name=$1;want=$2;verdict=$3;detail=$4;status=0
 git -C "$repo" add -A
 sh "$policy/workflow/ingredient-notes-route.sh" --root "$repo" --entry "$entry" --out "$w/$name.report" || status=$?
 if [ "$status" != "$want" ] || [ ! -s "$w/$name.report" ];then
  echo "FAIL: $name returned $status expected $want"
  if [ -s "$w/$name.report" ];then cat "$w/$name.report";fi
  exit 1
 fi
 sh "$policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v status="$verdict" -v detail="$detail" '
  $1=="result" && $2=="ingredient-changes-reported" && $3==status && index($5,detail) {found++}
  END{exit found!=1}
 ' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
cp "$w/caller" "$repo/$entry"
check canonical 0 pass 'dist/RELEASE_NOTES.md'
sed 's/--notes-file dist\/RELEASE_NOTES.md/--notes-file dist\/other.md/' "$w/caller" > "$repo/$entry"
check wrong-appcast-notes 1 fail 'appcast'
sed 's/--feed-dir dist/--feed-dir other/' "$w/caller" > "$repo/$entry"
check wrong-feed-directory 1 fail 'appcast'
sed 's|path: dist$|path: dist/RELEASE_NOTES.md|' "$w/caller" > "$repo/$entry"
check notes-only-upload 1 fail 'collect both'
awk '/- name: Sign \+ appcast$/ {sign=1} {print} sign && /run: \|$/ {print "          echo \"example > dist/RELEASE_NOTES.md\"";sign=0}' "$w/caller" > "$repo/$entry"
check literal-prose 0 pass 'dist/RELEASE_NOTES.md'
awk '/- name: Sign \+ appcast$/ {sign=1} {print} sign && /run: \|$/ {print "          echo replacement > dist/RELEASE_NOTES.md";sign=0}' "$w/caller" > "$repo/$entry"
check rewritten-before-sign 1 fail 'rewrites'
awk '/- name: The build must not have written into the source tree$/ {print "      - run: printf replacement > dist/RELEASE_NOTES.md"} {print}' "$w/caller" > "$repo/$entry"
check rewritten-after-sign 1 fail 'rewrites'
awk '/- name: The build must not have written into the source tree$/ {print "      - run: sh scripts/custom.sh"} {print}' "$w/caller" > "$repo/$entry"
check unresolved-intervening-write 2 blocked 'unresolved'
awk '{print} /- name: Sign \+ appcast$/ {print "        continue-on-error: true"}' "$w/caller" > "$repo/$entry"
check optional-appcast 1 fail 'required'
cp "$w/caller" "$repo/$entry"
printf '\n: >/dev/null\n' >> "$repo/scripts/sign_and_appcast.sh"
check unknown-signer 2 blocked 'shared'
printf 'PASS: policy-ingredient-notes-route\n'
