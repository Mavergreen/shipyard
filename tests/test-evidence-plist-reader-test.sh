#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh -- portable plist observations consume the same bound reader planned and independently rechecked by verification.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/test-evidence-plist.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$w/bin" "$w/readers" "$w/dist"
reader=$(sh "$here/scripts/fetch_stevedore.sh")
cp -p "$reader" "$w/readers/native"
ln -s ../readers/native "$w/bin/stevedore"
cat > "$r/input.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>observation</key><string>measured value</string></dict></plist>
PLIST
cat > "$r/tests/read-plist.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
set -eu
actual=$("$STEVEDORE" plist get "$SHIPYARD_TEST_INPUT" observation)
[ "$actual" = 'measured value' ]
printf 'observed: %s\n' "$actual"
SUITE
cat > "$r/stevedore" <<'CANDIDATE'
#!/bin/sh
printf 'executed\n' > "$0.ran"
exit 99
CANDIDATE
chmod +x "$r/stevedore"
printf 'plist\tread an actual fixture property\tportable-files,plist-reader\tfixture:input.plist\ttests/read-plist.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
host=$(uname -s)/$(uname -m);case "$host" in Linux/aarch64)host=Linux/arm64;;esac
PATH="$w/bin:$PATH";export PATH
STEVEDORE="$r/stevedore";export STEVEDORE
: > "$w/out";: > "$w/error"
fail() { printf 'FAIL: plist evidence: %s\n' "$1" >&2;cat "$w/out" "$w/error" >&2;exit 1; }
plan() {
 status=0
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier checkout --host "$host" --out "$w/$1.plan" > "$w/out" 2> "$w/error" || status=$?
 [ "$status" = "$2" ] || fail "planner exit $status, want $2"
}
run() {
 status=0
 (cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$1.plan" --evidence "$w/$1.evidence") > "$w/out" 2> "$w/error" || status=$?
 [ "$status" = "$2" ] || fail "runner exit $status, want $2"
}
verify() {
 status=0
 sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/measured.plan" --evidence "$w/measured.evidence" --dist "$w/dist" --out "$w/$1.report" > "$w/out" 2> "$w/error" || status=$?
 [ "$status" = "$2" ] || fail "verifier exit $status, want $2"
}
binder=$here/scripts/policy/plist-reader-binding.sh
first_binding=$(/bin/sh "$binder" "$r") || fail 'valid reader was not bound'
# readlink output must preserve a trailing newline in the link target so the
# hashed file is the same one the planned executable path actually invokes.
reader_with_newline=$(printf 'native\nx')
reader_with_newline=${reader_with_newline%x}
cp -p "$w/readers/native" "$w/readers/$reader_with_newline"
rm "$w/bin/stevedore"
ln -s "../readers/$reader_with_newline" "$w/bin/stevedore"
new_binding=$(/bin/sh "$binder" "$r") || fail 'second reader was not bound'
[ "$first_binding" != "$new_binding" ] || fail 'different resolved reader path retained the old binding'
rm "$w/bin/stevedore"
ln -s ../readers/native "$w/bin/stevedore"

plan measured 0
run measured 0
verify measured 0
grep -q '^observed: measured value$' "$w/measured.evidence/logs/1.log" || fail 'actual plist property was not observed'
awk -F '\t' '$1=="identity" && $2=="plist-reader-sha256" && length($3)==64 {n++} END{exit n!=1}' "$w/measured.report" || fail 'reader identity was not verified'

awk -F '\t' '$1=="identity" && $2=="plist-reader-sha256" {next} $1=="end" {print "end\t" n;next} {print;if($1!="schema")n++}' "$w/measured.plan" > "$w/unbound.plan"
run unbound 2
[ ! -e "$w/unbound.evidence" ] || fail 'an unbound tool started a suite'
printf 'reader bytes changed' >> "$w/readers/native"
verify changed-reader 2
[ ! -e "$w/changed-reader.report" ] || fail 'changed tool retained proof'
cp "$w/measured.plan" "$w/stale.plan"
run stale 2
[ ! -e "$w/stale.evidence" ] || fail 'changed reader started a suite'

rm "$w/bin/stevedore"
verify missing-reader 2
[ ! -e "$w/missing-reader.report" ] || fail 'missing tool retained proof'
ln -s "$r/stevedore" "$w/bin/stevedore"
plan candidate-owned 2
grep -q 'portable native plist reader is required' "$w/candidate-owned.plan" || fail 'candidate-owned tool did not block the selected reader'
[ ! -e "$r/stevedore.ran" ] || fail 'candidate-owned tool was executed'
printf 'PASS: test-evidence-plist-reader\n'
