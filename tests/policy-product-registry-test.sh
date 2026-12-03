#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/registry-unique.md -- source-bound registry checks share the native row validator rather than parsing diagnostic text.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-product-registry.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/scripts"
printf 'widget dev.mavergreen.widget widget\nwidget dev.mavergreen.other widget\n' > "$r/scripts/product-names"
printf '# none\n' > "$r/scripts/retiring-cross-names"
git -C "$r" add scripts
rc=0
sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: duplicate source registry returned $rc expected 1";cat "$w/report" "$w/error";exit 1; }
awk -F '\t' '$1=="result" && $2=="registry-unique" && $3=="fail" {n++} END{exit n!=1}' "$w/report" || { echo 'FAIL: source registry uniqueness not enforced';exit 1; }
verdict() {
 rule=$1;wanted=$2
 awk -F '\t' -v rule="$rule" -v wanted="$wanted" '$1=="result" && $2==rule {n++;if($3!=wanted)bad=1} END{exit bad || n!=1 ? 1 : 0}' "$w/report" || { echo "FAIL: $rule expected $wanted";cat "$w/report";exit 1; }
}
run() {
 expected=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: registry checkout returned $rc expected $expected";cat "$w/error" "$w/report";exit 1; }
}
verdict registry-name-safe pass
verdict registry-line-identity pass
printf 'widget dev.mavergreen.widget widget\nhelper dev.mavergreen.helper widget\n' > "$r/scripts/product-names"
run 0
verdict registry-unique pass
verdict registry-name-safe pass
verdict registry-line-identity pass
cp "$r/scripts/product-names" "$w/good-names"
printf 'widget dev.mavergreen.widget widget\nother dev.mavergreen.widget widget\n' > "$r/scripts/product-names"
run 1;verdict registry-unique fail
printf 'base dev.mavergreen.base widget\n' > "$r/scripts/product-names"
run 1;verdict registry-name-safe fail
printf 'widget1 dev.mavergreen.widget1 widget-1\n' > "$r/scripts/product-names"
run 1;verdict registry-line-identity fail
printf 'widget1 dev.mavergreen.widget.widget1 widget-1\n' > "$r/scripts/product-names"
run 0;verdict registry-line-identity pass
printf 'widget-cross dev.mavergreen.widget-cross widget\n' > "$r/scripts/product-names"
run 0
verdict registry-name-safe pass
awk -F '\t' '$1=="deferred" && $2=="registry-no-new-cross" {found=1} END{exit !found}' "$w/report" || { echo 'FAIL: cross-row acceptance was confused with retirement history proof';exit 1; }
printf 'widget dev.mavergreen.widget\n' > "$r/scripts/product-names"
run 2;verdict registry-unique blocked
: > "$r/scripts/product-names"
run 2;verdict registry-name-safe blocked
cp "$w/good-names" "$r/scripts/product-names"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
printf 'widget dev.mavergreen.other widget\n' >> "$r/scripts/product-names"
sh "$here/scripts/policy/rules/product-registry.sh" registry-unique --root "$r" --snapshot "$w/source" --kind product > "$w/report"
verdict registry-unique blocked
cp "$w/good-names" "$r/scripts/product-names"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export"
verdict registry-unique pass
mv "$r/scripts/product-names" "$w/referent"
ln -s "$w/referent" "$r/scripts/product-names"
run 2;verdict registry-unique blocked
rm "$r/scripts/product-names"
cp "$w/referent" "$r/scripts/product-names"
git -C "$r" rm --cached -f scripts/product-names > /dev/null
run 2;verdict registry-name-safe blocked
git -C "$r" add scripts/product-names
printf 'base dev.mavergreen.base widget\n' > "$r/scripts/product-names"
run 1 --kind non-product
verdict registry-name-safe fail
cp "$w/good-names" "$r/scripts/product-names"
git -C "$r" rm --cached -f scripts/product-names scripts/retiring-cross-names > /dev/null
rm "$r/scripts/product-names" "$r/scripts/retiring-cross-names"
run 0
verdict registry-unique not-applicable
verdict registry-name-safe not-applicable
verdict registry-line-identity not-applicable
printf 'PASS: policy-product-registry\n'
