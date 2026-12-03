#!/bin/sh
# platform: host-agnostic
# spec: scripts/build-equivalence.sh -- aggregate deviation usage only after every declared build pair is compared; the original two-input interface retains its checks.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-batch.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/repo" "$w/a one/bin" "$w/b one/bin" "$w/a two/bin" "$w/b two/bin"
printf 'same\n' > "$w/a one/bin/stable"
cp "$w/a one/bin/stable" "$w/b one/bin/stable"
printf 'old build metadata\n' > "$w/a two/bin/variable"
printf 'new build metadata\n' > "$w/b two/bin/variable"
printf '# Ingredients\n\n## Conformance deviations\n\n- build-equivalence:bin/variable: genuine reviewed build metadata variation\n' > "$w/repo/INGREDIENTS.md"
frame() {
 printf 'schema\tshipyard-equivalence-inputs/v1\n' > "$w/$1"
 count=0
 for pair in one two;do
  [ "$pair" != two ] || [ "$2" = complete ] || continue
  printf 'pair\t%s\t' "$pair" >> "$w/$1"
  printf '%s' "$w/a $pair" | sh "$here/scripts/policy/format.sh" encode >> "$w/$1"
  printf '\t' >> "$w/$1"
  printf '%s' "$w/b $pair" | sh "$here/scripts/policy/format.sh" encode >> "$w/$1"
  printf '\n' >> "$w/$1"
  count=$((count+1))
 done
 printf 'end\t%s\n' "$count" >> "$w/$1"
}
run() {
 want=$1;file=$2;rc=0
 sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/$file" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: equivalence $file returned $rc expected $want";cat "$w/error" "$w/out";exit 1; }
}
frame all complete
run 0 all
printf 'bytes\ttwo/bin/variable\tbin/variable\n' > "$w/expected-batch"
cmp -s "$w/expected-batch" "$w/out" || { echo 'FAIL: batch stdout lost pair or deviation identity';exit 1; }
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" "$w/a two" "$w/b two" > "$w/out" 2> "$w/error"
printf 'bytes\tbin/variable\tbin/variable\n' > "$w/expected-legacy"
cmp -s "$w/expected-legacy" "$w/out" || { echo 'FAIL: two-positional stdout changed';exit 1; }
# spec: scripts/build-equivalence.sh -- The very same declaration is unused when the subject which needs it is absent.
frame first first
run 1 first
grep -q '^unused' "$w/out" || { echo 'FAIL: missing pair hid unused deviation';exit 1; }
printf 'unexcused\n' > "$w/b one/bin/stable"
run 1 all
printf 'same\n' > "$w/b one/bin/stable"
sed '$d' "$w/all" > "$w/truncated"
run 2 truncated
awk -F '\t' 'BEGIN{OFS="\t"} $1=="pair" {$2="duplicate"} {print}' "$w/all" > "$w/duplicate"
run 2 duplicate
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" "$w/a one" "$w/b one" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && grep -q '^unused' "$w/out" || { echo 'FAIL: legacy pair waived its unused check';exit 1; }
mv "$w/b two" "$w/moved"
run 2 all
[ ! -s "$w/out" ] || { echo 'FAIL: missing later input exposed partial batch stdout';exit 1; }
mv "$w/moved" "$w/b two"
# spec: scripts/build-equivalence.sh -- Include real package unpacking after a directory comparison so glob state from the first pair cannot silently hide later package components.

mkdir "$w/package-root"
cp -pR "$w/a one/." "$w/package-root"
chmod -R go-w "$w/package-root"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/package-root" --identifier dev.mavergreen.fixture --version 1.0 --install-location / --out "$w/fixture % package.pkg" > "$w/package.log" 2>&1
awk -F '\t' 'BEGIN{OFS="\t"} $1!="end" {print}' "$w/all" > "$w/with-package"
printf 'pair\tpackage\t' >> "$w/with-package"
printf '%s' "$w/fixture % package.pkg" | sh "$here/scripts/policy/format.sh" encode >> "$w/with-package"
printf '\t' >> "$w/with-package"
printf '%s' "$w/fixture % package.pkg" | sh "$here/scripts/policy/format.sh" encode >> "$w/with-package"
printf '\nend\t3\n' >> "$w/with-package"
run 0 with-package
cmp -s "$w/expected-batch" "$w/out" || { echo 'FAIL: package pair changed complete-set usage or stdout';exit 1; }
printf 'PASS: policy-build-equivalence-batch\n'
