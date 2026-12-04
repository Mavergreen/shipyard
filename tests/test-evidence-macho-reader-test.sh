#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh -- portable Mach-O slice observations bind both native reader invocations and the measured artifact.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/test-evidence-macho.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$w/bin" "$w/readers" "$w/dist"
compiler=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
cp -p "$compiler/bin/llvm-lipo" "$w/readers/lipo"
cp -p "$compiler/bin/llvm-otool" "$w/readers/otool"
ln -s ../readers/lipo "$w/bin/llvm-lipo"
ln -s ../readers/otool "$w/bin/llvm-otool"
printf 'int artifact_slice(void) { return 42; }\n' > "$w/fixture.c"
"$compiler/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c "$w/fixture.c" -o "$w/dist/slice.o"
chmod a-x "$w/dist/slice.o"
cat > "$r/tests/read-slice.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
set -eu
[ -n "$LIPO" ] && [ -n "$OTOOL" ]
[ ! -x "$SHIPYARD_TEST_INPUT" ]
facts=$(/bin/sh "$SHIPYARD_SCRIPTS/macho-slices.sh" --require-readable "$SHIPYARD_TEST_INPUT")
set -- $facts
[ "$#" = 4 ] && [ "$1" = x86_64 ] && [ "$2" = OBJECT ]
printf 'inspected: %s %s\n' "$1" "$2"
SUITE
cat > "$r/reader" <<'CANDIDATE'
#!/bin/sh
printf 'executed\n' > "$0.ran"
exit 99
CANDIDATE
chmod +x "$r/reader"
printf 'slice\tread the target architecture and filetype\tartifact,macho-reader\tartifact:slice\ttests/read-slice.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
source=$(shasum -a 256 < "$w/source" | cut -c1-64)
subject=$(shasum -a 256 < "$w/dist/slice.o" | cut -c1-64)
printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tslice\t%s\t%s\nend\t2\n' \
 "$source" "$w/dist/slice.o" "$subject" > "$w/artifacts"
host=$(uname -s)/$(uname -m);case "$host" in Linux/aarch64)host=Linux/arm64;;esac
PATH="$w/bin:$PATH";export PATH
LIPO="$r/reader";OTOOL="$r/reader";export LIPO OTOOL
fail() { printf 'FAIL: macho evidence: %s\n' "$1" >&2;cat "$w/out" "$w/error" >&2;exit 1; }
plan() {
 status=0
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier artifact --host "$host" \
  --artifacts "$w/artifacts" --out "$w/$1.plan" > "$w/out" 2> "$w/error" || status=$?
 [ "$status" = "$2" ] || fail "planner exit $status, want $2"
}
run() {
 status=0
 (cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$1.plan" --artifacts "$w/artifacts" \
  --dist "$w/dist" --evidence "$w/$1.evidence") > "$w/out" 2> "$w/error" || status=$?
 [ "$status" = "$2" ] || fail "runner exit $status, want $2"
}
verify() {
 status=0
 sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/measured.plan" --evidence "$w/measured.evidence" \
  --dist "$w/dist" --out "$w/$1.report" > "$w/out" 2> "$w/error" || status=$?
 [ "$status" = "$2" ] || fail "verifier exit $status, want $2"
}
plan measured 0
run measured 0
verify measured 0
grep -q '^inspected: x86_64 OBJECT$' "$w/measured.evidence/logs/1.log" || fail 'actual Mach-O slice was not observed'
awk -F '\t' '$1=="identity" && $2=="macho-reader-sha256" && length($3)==64 {n++} END{exit n!=1}' "$w/measured.report" ||
 fail 'complete reader identity was not verified'

printf 'reader bytes changed' >> "$w/readers/lipo"
verify changed-lipo 2
cp "$w/measured.plan" "$w/stale.plan"
run stale 2
[ ! -e "$w/stale.evidence" ] || fail 'changed lipo started a suite'
cp -p "$compiler/bin/llvm-lipo" "$w/readers/lipo"
rm "$w/bin/llvm-otool"
verify missing-otool 2
[ ! -e "$w/missing-otool.report" ] || fail 'missing otool retained proof'
ln -s "$r/reader" "$w/bin/llvm-otool"
plan candidate-otool 2
[ ! -e "$r/reader.ran" ] || fail 'candidate-owned tool was executed'
printf 'PASS: test-evidence-macho-reader\n'
