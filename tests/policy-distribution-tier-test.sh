#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- artifact checks add source-planned native conformance and compatibility to checkout.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-distribution-tier.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w"
git -C "$r" remote add origin https://github.com/Mavergreen/widget.git
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist"
asset=$w/dist/widget-1.2-mavericks.1
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$here/scripts/fetch_sdk.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'extern int open(const char*,int,...); int main(void){open("%s/target-ran",1537,0600);return 99;}\n' "$w" > "$w/main.c"
cat > "$w/incompatible.c" <<'C'
extern int clock_gettime(int, void *);
extern int getattrlistbulk(int, void *, void *, unsigned long, unsigned long);
int main(void) {
  return clock_gettime(0, 0) || getattrlistbulk(-1, 0, 0, 0, 0);
}
C
compile() {
 "$cl/bin/clang" --no-default-config -w -isysroot "$sdk" -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-undefined,dynamic_lookup -Wl,-platform_version,macos,10.9,10.9 -Wl,-no_adhoc_codesign "$1" -o "$asset"
}
fail() { printf 'FAIL: artifact tier: %s\n' "$1" >&2;cat "$w/out" "$w/error" >&2;exit 1; }
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || fail "exit $rc, expected $want"
 sh "$here/scripts/policy/format.sh" validate "$w/out" || fail 'incomplete public report'
}
check_result() {
 awk -F '\t' -v id="$1" -v status="$2" '$1=="result" && $2==id && $3==status {found=1} END{exit !found}' "$w/out" || fail "missing $1 $2"
}
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="repository" {$3="Mavergreen/another-product"} {print}' "$w/no-package" > "$w/wrong-origin"
run 2 --dist "$w/dist" --release-context "$w/wrong-origin"
check_result artifact-coherent blocked
grep -q 'GitHub origin does not match the planned repository' "$w/error" || fail 'context repository was not checked against the checkout origin'
compile "$w/main.c"
run 0 --dist "$w/dist" --release-context "$w/no-package"
check_result ingredients-present pass
check_result producer-complete pass
check_result identifier not-applicable
check_result bundle-id not-applicable
check_result launchd-label not-applicable
check_result x86-signature-optional pass
check_result artifact-coherent pass
check_result compat-symbols pass
awk -F '\t' '$1=="summary" && $3=="artifact" {summary=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} END{exit !(summary && authority)}' "$w/out" || fail 'lost artifact scope or authority'
[ ! -e "$w/target-ran" ] || fail 'inspection executed a target'

cp -R "$here/scripts" "$w/partial-scripts"
mv "$w/partial-scripts/artifact-facts.sh" "$w/partial-scripts/complete-artifact-facts.sh"
cat > "$w/partial-scripts/artifact-facts.sh" <<'PRODUCER'
#!/bin/sh
sh "$(dirname "$0")/complete-artifact-facts.sh" "$@" || exit "$?"
printf 'registered trailing none none\n'
PRODUCER
rc=0
sh "$w/partial-scripts/policy-check.sh" --root "$r" --format records --dist "$w/dist" \
 --release-context "$w/no-package" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || fail "accepted a nonterminal completion marker (exit $rc)"
sh "$here/scripts/policy/format.sh" validate "$w/out" || fail 'incomplete blocked public report'
check_result producer-complete blocked
run 2 --dist "$w/dist"
check_result artifact-coherent blocked

cp -p "$asset" "$w/dist/unplanned"
run 2 --dist "$w/dist" --release-context "$w/no-package"
check_result artifact-coherent blocked
rm "$w/dist/unplanned"
printf 'feed\tfeed\twidget.xml\t-\n' >> "$r/release-artifacts.tsv"
run 2 --dist "$w/dist" --release-context "$w/no-package"
check_result artifact-coherent blocked
# spec: scripts/policy/rules/artifact.sh -- a feedback plan needs every final subject declared by the source.
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
compile "$w/incompatible.c"
run 1 --dist "$w/dist" --release-context "$w/no-package"
check_result artifact-coherent pass
check_result compat-symbols fail
grep -q 'post-10.9 undefined import(s)' "$w/error" || fail 'the denied imports were not named'
grep -Eq '^[[:space:]]*_clock_gettime$' "$w/error" || fail 'the clock import was not named'
grep -Eq '^[[:space:]]*_getattrlistbulk$' "$w/error" || fail 'the later import was not named'

printf '1.2\n' > "$r/VERSION";git -C "$r" add -f VERSION
run 1 --dist "$w/dist" --release-context "$w/no-package"
check_result version-untracked fail
if awk -F '\t' '$1=="result" && ($2=="artifact-coherent" || $2=="compat-symbols") {seen=1} END{exit !seen}' "$w/out";then
 fail 'artifact code ran after checkout failure'
fi
sh "$here/scripts/policy-check.sh" --list > "$w/registered"
grep -q '^compat-symbols[[:blank:]]implemented[[:blank:]]' "$w/registered" || fail 'the measured compatibility gate was not registered'
printf 'PASS: policy-distribution-tier\n'
