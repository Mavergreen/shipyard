#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/notes-three-boundaries.md -- each independent notes boundary must see the exact source-selected release and all three verdicts stay visible.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}"
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-boundaries-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/source
dist=$w/dist
entry=.github/workflows/release.yml
mkdir -p "$repo/.github/workflows" "$repo/scripts" "$dist"
git -C "$repo" init -q
cp "$here/$entry" "$repo/$entry"
cp "$here/.github/workflows/publish-release.yml" "$repo/.github/workflows/publish-release.yml"
for helper in gen_appcast.sh sign_and_appcast.sh assert_appcast_upgradeable.sh artifact-facts.sh check-artifact-conformance.sh assert-tree-clean.sh;do
 cp "$here/scripts/$helper" "$repo/scripts/$helper"
done
version=1.2.3
notes=RELEASE_NOTES.md
appcast=shipyard.xml
cat > "$w/good-notes" <<'NOTES'
## Shipyard 1.2.3

### What changed

- Improve release evidence.
NOTES
sed 's/Improve release evidence/Select an unrelated release body/' "$w/good-notes" > "$w/other-notes"
sed '1s/1.2.3/1.2.4/' "$w/good-notes" > "$w/wrong-version-notes"
render_feed() {
 sh "$scripts/gen_appcast.sh" Shipyard "$version" \
  "https://github.com/Mavergreen/shipyard/releases/download/v$version/shipyard-$version.pkg" 10.9.5 "$1" 'sparkle:edSignature="fixture" length="100"' > "$dist/$appcast"
}
run() {
 name=$1;expected=$2;source_status=$3;body_status=$4;artifact_status=$5
 git -C "$repo" add -A
 code=0
 sh "$scripts/policy/notes-boundaries.sh" --root "$repo" --entry "$entry" --dist "$dist" \
  --notes "$notes" --appcast "$appcast" --version "$version" --out "$w/$name.report" || code=$?
 if [ "$code" != "$expected" ];then
  echo "FAIL: $name returned $code, expected $expected"
  if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi
  exit 1
 fi
 sh "$scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v source="$source_status" -v body="$body_status" -v artifact="$artifact_status" '
  $1=="result" && $2=="notes-three-boundaries" {count[$4]++;r[$4]=$3}
  $1=="identity" && $2=="execution-authority" {authority=$3}
  END {exit !(authority=="none" &&
              count["source-wiring"]==1 && r["source-wiring"]==source &&
              count["publisher-body"]==1 && r["publisher-body"]==body &&
              count["artifact-description"]==1 && r["artifact-description"]==artifact)}
 ' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
cp "$w/good-notes" "$dist/$notes"
render_feed "$dist/$notes"
run all-three 0 pass pass pass

sed 's/--notes-file dist\/RELEASE_NOTES.md/--notes-file dist\/handwritten.md/' "$here/$entry" > "$repo/$entry"
run source-contradiction 1 fail pass pass
cp "$here/$entry" "$repo/$entry"

cp "$w/wrong-version-notes" "$dist/$notes"
render_feed "$dist/$notes"
run wrong-publisher-title 1 pass fail pass
cp "$w/good-notes" "$dist/$notes"

render_feed "$w/other-notes"
run wrong-description 1 pass pass fail
rm "$dist/$appcast"
run no-appcast 2 pass pass blocked

render_feed "$dist/$notes"
sed 's|uses: \./\.github/workflows/publish-release\.yml$|uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|' "$here/$entry" > "$repo/$entry"
run moving-source 2 blocked pass pass
cp "$here/$entry" "$repo/$entry"

mv "$dist/$appcast" "$dist/other.xml";appcast=other.xml
run wrong-selected-artifact 1 fail pass pass
sh "$scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="notes-three-boundaries" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry"
printf 'PASS: policy-notes-boundaries\n'
