#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/scaffold.sh -- ordinary checkout validates only the declared scaffold's source-bound owned files.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-scaffold-drift.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/product;scripts=$here/scripts
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tWidget\nidentity\tversioning\tport\nidentity\tupstream-version\t1.2.3\nidentity\trelease-model\tdeliberate\nend\t4\n' > "$w/facts"
sh "$scripts/shipyard-scaffold.sh" outside-upstream widget --out "$r" --facts "$w/facts" >/dev/null
git -C "$r" init -q
git -C "$r" add .
printf 'Product-owned README\n' > "$r/README.md"
printf '#!/bin/sh\ntouch "%s"\nexit 99\n' "$w/ran" > "$r/build/build.sh"
sh "$scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
rc=0
sh "$scripts/shipyard-scaffold.sh" --check "$r" --snapshot "$w/snapshot" > "$w/native" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: source-bound scaffold check returned $rc";exit 1; }

assert_result() {
 awk -F '\t' -v verdict="$1" '$1=="result" && $2=="scaffold-drift" {rows++;if($3==verdict)found=1} END{exit !(rows==1 && found)}' "$2" ||
  { echo "FAIL: missing scaffold-drift $1";cat "$2";exit 1; }
}
run() {
 expected=$1;verdict=$2;shift 2
 rc=0;sh "$scripts/policy-check.sh" --format records --root "$r" "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $verdict returned $rc, expected $expected";cat "$w/error" "$w/report";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/report"
 assert_result "$verdict" "$w/report"
 [ "$#" = 0 ] || return 0
 ordinary_expected=$expected
 [ "$expected" != 2 ] || ordinary_expected=1
 ordinary_status=0
 (cd "$r" && sh "$scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || ordinary_status=$?
 if [ "$ordinary_status" != "$ordinary_expected" ]; then
   cat "$w/ordinary"
   printf 'FAIL: ordinary scaffold %s returned %s, expected %s\n' "$verdict" "$ordinary_status" "$ordinary_expected"
   exit 1
 fi
 case "$verdict" in
   fail) grep -Eq 'owned (file|mode) drift: build/release-plan[.]sh|owned file must be tracked: build/msc[.]sh|local conventions skill shadows the Mavergreen marketplace' "$w/ordinary" ;;
   blocked) grep -Fq 'could not validate source-bound owned files' "$w/ordinary" ;;
 esac
}
run 0 pass
[ ! -e "$w/ran" ] && [ "$(cat "$r/README.md")" = 'Product-owned README' ] ||
 { echo 'FAIL: checkout executed or rewrote editable source';exit 1; }
sh "$scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 pass --export-manifest "$w/export"

# spec: scripts/policy/rules/scaffold-render.sh -- a locally present,
#       unindexed generated wrapper would be absent in CI.
git -C "$r" rm -q --cached build/msc.sh
run 1 fail
grep -Fq 'owned file must be tracked: build/msc.sh' "$w/report"
grep -Fq 'owned file must be tracked: build/msc.sh' "$w/ordinary"
git -C "$r" add build/msc.sh
run 0 pass

# spec: scripts/policy/rules/scaffold-render.sh -- new scaffold discovery uses the marketplace copy and rejects a local shadow.
local_skill=.claude/skills/mavergreen-conventions/SKILL.md
unrelated_skill=.claude/skills/unrelated/SKILL.md
mkdir -p "$r/${local_skill%/*}" "$r/${unrelated_skill%/*}"
printf '# Unrelated project skill\n' > "$r/$unrelated_skill"
git -C "$r" add "$unrelated_skill"
run 0 pass
cp "$here/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md" "$r/$local_skill"
run 1 fail
grep -Fq "local conventions skill shadows the Mavergreen marketplace: $local_skill" "$w/report"
git -C "$r" add "$local_skill"
run 1 fail
grep -Fq "local conventions skill shadows the Mavergreen marketplace: $local_skill" "$w/report"
grep -Fq "local conventions skill shadows the Mavergreen marketplace: $local_skill" "$w/ordinary"
rc=0
sh "$scripts/shipyard-scaffold.sh" --check "$r" > "$w/scratch-shadow" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/scratch-shadow" ] || { echo 'FAIL: direct scaffold check accepted the local copy';exit 1; }
grep -Fq "local conventions skill shadows the Mavergreen marketplace: $local_skill" "$w/error"
git -C "$r" rm -q -f "$local_skill"
run 0 pass

cp "$r/build/release-plan.sh" "$w/release-plan"
printf '# different owned caller\n' >> "$r/build/release-plan.sh"
run 1 fail
cp "$w/release-plan" "$r/build/release-plan.sh"
chmod 644 "$r/build/release-plan.sh"
run 1 fail
chmod 755 "$r/build/release-plan.sh"

cp "$r/.shipyard-scaffold.tsv" "$w/manifest"
sed 's/Widget/Updated Widget/' "$w/manifest" > "$r/.shipyard-scaffold.tsv"
rc=0;sh "$scripts/shipyard-scaffold.sh" --check "$r" --snapshot "$w/snapshot" > "$w/native" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/native" ] || { echo 'FAIL: source-bound checker used a different valid manifest';exit 1; }
sed '$d' "$w/manifest" > "$r/.shipyard-scaffold.tsv"
run 2 blocked
sh "$scripts/policy/rules/scaffold.sh" scaffold-drift --root "$r" --snapshot "$w/snapshot" --kind product > "$w/stale"
assert_result blocked "$w/stale"
cp "$w/manifest" "$r/.shipyard-scaffold.tsv"
git -C "$r" rm --cached -q .shipyard-scaffold.tsv
run 2 blocked
rm "$r/.shipyard-scaffold.tsv"
run 0 not-applicable
printf 'PASS: policy-scaffold-drift\n'
