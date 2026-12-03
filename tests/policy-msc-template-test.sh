#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/msc-template.md -- committed discovery copies are byte-identical to shared data; declarations excuse only matching copies, and source is never executed.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/msc-template.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: msc-template exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
}
verdict() {
 awk -F '\t' -v path="$1" -v want="$2" '$1=="result" && $2=="msc-template" && $4==path {n++;actual=$3} END{exit n!=1 || actual!=want}' "$w/report" || { echo "FAIL: msc-template $1 expected $2";cat "$w/report";exit 1; }
}
printf '#!/bin/sh\n: > "%s"\nexit 99\n' "$w/executed" > "$r/msc.sh"
rc=0;sh "$r/msc.sh" || rc=$?
[ "$rc" = 99 ] && [ -e "$w/executed" ] || { echo 'FAIL: execution-marker fixture calibration';exit 1; }
rm "$w/executed";git -C "$r" add msc.sh
run 1;verdict msc.sh fail
[ ! -e "$w/executed" ] || { echo 'FAIL: candidate discovery script was executed';exit 1; }
cp "$here/scripts/templates/msc.sh" "$r/msc.sh";git -C "$r" add msc.sh
run 0;verdict msc.sh pass
mkdir -p "$r/build";cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
printf '\n' >> "$r/build/msc.sh";git -C "$r" add build/msc.sh
run 1;verdict msc.sh pass;verdict build/msc.sh fail
cp "$r/INGREDIENTS.md" "$w/ingredients"
printf '\n## Conformance deviations\n\n- msc-template:build/msc.sh: fixture-specific alternate discovery; exit: adopt the shared template\n' >> "$r/INGREDIENTS.md";git -C "$r" add INGREDIENTS.md
run 0;verdict msc.sh pass;verdict build/msc.sh exempt-with-record
grep -q 'fixture-specific alternate discovery' "$w/report" || { echo 'FAIL: exception reason not recorded';exit 1; }
printf '\n' >> "$r/msc.sh";git -C "$r" add msc.sh
run 1;verdict msc.sh fail;verdict build/msc.sh exempt-with-record
cp "$w/ingredients" "$r/INGREDIENTS.md";git -C "$r" add INGREDIENTS.md
cp "$here/scripts/templates/msc.sh" "$r/msc.sh";cp "$r/msc.sh" "$r/build/msc.sh";git -C "$r" add msc.sh build/msc.sh
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export";verdict msc.sh pass;verdict build/msc.sh pass
git -C "$r" rm -q --cached msc.sh build/msc.sh
printf 'exit 99\n' > "$r/msc.sh";printf 'exit 99\n' > "$r/build/msc.sh"
run 0;verdict . not-applicable
cp "$here/scripts/templates/msc.sh" "$r/msc.sh";git -C "$r" add msc.sh
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
rule() {
 sh "${2:-$here/scripts/policy/rules/templates.sh}" msc-template --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report" 2> "$w/rule-error"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 verdict "$1" "$3"
}
printf '\n' >> "$r/msc.sh"
rule msc.sh '' blocked
cp "$here/scripts/templates/msc.sh" "$r/msc.sh"
rule msc.sh '' pass
mv "$r/msc.sh" "$w/outside-copy";ln -s "$w/outside-copy" "$r/msc.sh"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/linked"
mv "$w/linked" "$w/snapshot"
rule msc.sh '' blocked
rm "$r/msc.sh";mv "$w/outside-copy" "$r/msc.sh"
printf '\n## Conformance deviations\n\n- msc-template:msc.sh:\n' >> "$r/INGREDIENTS.md"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/malformed"
mv "$w/malformed" "$w/snapshot"
rule INGREDIENTS.md '' blocked
cp "$w/ingredients" "$r/INGREDIENTS.md"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/restored"
mv "$w/restored" "$w/snapshot"
printf '\n' >> "$r/INGREDIENTS.md"
rule INGREDIENTS.md '' blocked
cp "$w/ingredients" "$r/INGREDIENTS.md"
mkdir -p "$w/broken/policy/rules"
cp "$here/scripts/policy/format.sh" "$w/broken/policy/format.sh"
cp "$here/scripts/policy/rules/templates.sh" "$w/broken/policy/rules/templates.sh"
rule . "$w/broken/policy/rules/templates.sh" blocked
printf 'PASS: policy-msc-template\n'
