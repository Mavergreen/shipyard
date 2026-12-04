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

# The standalone runner may be tested before its registry row is integrated.
if ! awk -F '\t' '$1=="scaffold-drift" && $8=="implemented" {found=1} END{exit !found}' "$scripts/policy/registry.tsv";then
 cp -pR "$scripts" "$w/scripts"
 scripts=$w/scripts
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="scaffold-drift" {$4="rules/scaffold.sh";$8="implemented"} {print}' "$scripts/policy/registry.tsv" > "$w/registry"
 cp "$w/registry" "$scripts/policy/registry.tsv"
fi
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
}
run 0 pass
[ ! -e "$w/ran" ] && [ "$(cat "$r/README.md")" = 'Product-owned README' ] ||
 { echo 'FAIL: checkout executed or rewrote editable source';exit 1; }
sh "$scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 pass --export-manifest "$w/export"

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
