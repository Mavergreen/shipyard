#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/notes-readme-next-release.md -- the frozen legacy README is reviewed only for the selected release proposal.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}"
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-readme-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/product
path=release-notes/README.md
mkdir -p "$repo/release-notes"
git -C "$repo" init -q
printf '# Widget\n' > "$repo/README.md"
printf '# Release notes\n\nOlder local release instructions.\n' > "$w/stale"
cp "$w/stale" "$repo/$path"
commit() {
 git -C "$repo" add -A
 git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false commit -qm "$1"
}
commit legacy
run() {
 name=$1;operation=$2;want=$3;verdict=$4
 head=$(git -C "$repo" rev-parse HEAD)
 sh "$scripts/policy/snapshot.sh" --root "$repo" --out "$w/$name.source"
 shasum -a 256 < "$w/$name.source" > "$w/hash"
 read -r digest rest < "$w/hash"
 case "$operation" in release)scope=release-publish;;push)scope=git-push;;*)exit 2;;esac
 {
  printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\t%s\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n' "$operation"
  printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\t%s\nend\t8\n' "$head" "$head" "$digest" "$scope"
 } > "$w/proposal"
 {
  printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n'
  printf 'identity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$head" "$(date +%s)"
  printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\n'
  if [ "$operation" = release ];then
   printf 'coverage\treleases\tcomplete\nrelease\t123\nend\t10\n'
  else
   printf 'end\t8\n'
  fi
 } > "$w/observed"
 code=0
 sh "$scripts/lifecycle-preflight.sh" --operation "$operation" --root "$repo" --proposal "$w/proposal" \
  --observed "$w/observed" --out "$w/$name.report" || code=$?
 if [ "$code" != "$want" ];then
  echo "FAIL: $name returned $code, expected $want"
  if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi
  exit 1
 fi
 sh "$scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v expected="$verdict" '
  $1=="result" && $2=="notes-readme-next-release" {n++;seen=$3}
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  END{exit !(authority==1 && (expected=="absent" ? !n : n==1 && seen==expected))}
 ' "$w/$name.report"
}
run ordinary-push push 0 absent
run stale-selected-release release 1 fail
cmp -s "$w/stale" "$repo/$path"
sh "$scripts/release-notes.sh" --readme-pointer > "$w/pointer"
printf '%s\n' '[Release notes conventions](https://github.com/Mavergreen/shipyard/blob/main/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md#release-notes)' > "$w/expected"
cmp -s "$w/expected" "$w/pointer"
cp "$w/pointer" "$repo/$path"
commit migrate
run migrated-selected-release release 0 pass
git -C "$repo" rm -q "$path"
commit omit
run no-legacy-readme release 0 not-applicable
mkdir -p "$repo/release-notes"
ln -s ../README.md "$repo/$path"
commit link
run linked-readme release 2 blocked
sh "$scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="notes-readme-next-release" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry"
printf 'PASS: policy-notes-readme\n'
