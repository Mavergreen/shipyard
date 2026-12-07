#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/test-version-not-literal.md -- product version assertions bind expected values to the tracked upstream pin.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-test-version-source.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/port
policy_fixture "$r"
mkdir "$r/tests"
git -C "$r" remote add origin https://github.com/Mavergreen/fd.git
printf '9.1.0\n' > "$r/UPSTREAM_VERSION"
test_source=$r/tests/build-test.sh
cat > "$w/check" <<'SH'
#!/bin/sh
# platform: host-agnostic
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FD="$STAGE/bin/fd"
PIN=$(cat "$ROOT/UPSTREAM_VERSION")
[ "$("$FD" --version)" = "fd $PIN" ]
SH
cp "$w/check" "$test_source"
run() {
 expected=$1;where=$2;name=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/test-version-not-literal.sh" test-version-not-literal --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
 rm "$w/snapshot"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v verdict="$expected" -v location="$where" '
  $1=="result" && $2=="test-version-not-literal" && $3==verdict && ($4==location || index($4,location ":")==1){found++}
  END{exit found!=1}
 ' "$w/report" || { printf 'FAIL: %s must report %s at %s\n' "$name" "$expected" "$where";cat "$w/report";exit 1; }
}
ordinary() {
 expected=$1; diagnostic=$2
 rc=0
 (cd "$r" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || rc=$?
 [ "$rc" = "$expected" ] || {
  printf 'FAIL: ordinary expected exit %s but returned %s\n' "$expected" "$rc"
  cat "$w/ordinary"; exit 1
 }
 [ "$diagnostic" = - ] || grep -Fq "$diagnostic" "$w/ordinary"
}
run pass tests/build-test.sh pinned-direct-assertion
ordinary 0 -
sed 's/fd \$PIN/fd 9.1.0/' "$w/check" > "$test_source"
run fail tests/build-test.sh real-hardcoded-product-version
ordinary 1 'hardcodes the expected upstream version'
grep -Fq 'tests/build-test.sh:' "$w/ordinary"
# spec: scripts/policy/rules/test-version-not-literal.sh -- ordinary non-product checkouts do not need a full assertion snapshot.
git -C "$r" remote remove origin
mv "$test_source" "$w/removed-test"
ordinary 0 -
if [ -s "$w/ordinary" ] && grep -Fq 'policy-snapshot:' "$w/ordinary";then
  printf 'FAIL: an ordinary non-product checkout must not require a policy snapshot\n';cat "$w/ordinary";exit 1
fi
mv "$w/removed-test" "$test_source"
git -C "$r" remote add origin https://github.com/Mavergreen/fd.git
sed 's/fd \$PIN/fd $PIN 9.1.0/' "$w/check" > "$test_source"
run fail tests/build-test.sh literal-mixed-with-pin
sed 's/PIN=$(cat .*UPSTREAM_VERSION")/PIN=9.1.0/' "$w/check" > "$test_source"
run fail tests/build-test.sh hardcoded-expectation-through-variable
sed 's/fd \$PIN/fd $ELSEWHERE/' "$w/check" > "$test_source"
run blocked tests/build-test.sh unknown-version-source
ordinary 1 'the product version expectation cannot be bound to UPSTREAM_VERSION'
grep -Fq 'tests/build-test.sh:' "$w/ordinary"
awk '/^PIN=/ {print "cat() { printf \0479.1.0\\n\047; }"} {print}' "$w/check" > "$test_source"
run blocked tests/build-test.sh shadowed-pin-reader
awk '/^PIN=/ {print "PIN=$(tr -d \047\\n\047 2< \"$ROOT/UPSTREAM_VERSION\" < /dev/null)";next} {print}' \
 "$w/check" > "$test_source"
run blocked tests/build-test.sh pin-is-not-stdin
cat >> "$w/check" <<'SH'
case "$("$TMPDIR/mock-fd" --version)" in 'fd 9.9.9') : ;; esac
SH
cp "$w/check" "$test_source"
run pass tests/build-test.sh fixture-version-is-not-a-product-assertion
sed '$d' "$w/check" > "$w/direct"
sed '$d' "$w/direct" > "$test_source"
cat >> "$test_source" <<'SH'
actual="$("$FD" --version)"
first="$(printf '%s\n' "$actual" | sed -n 1p)"
case "$first" in "fd $PIN"|"fd $PIN "*) : ;; *) exit 1 ;; esac
SH
run pass tests/build-test.sh pinned-case-assertion
sed 's/fd \$PIN/fd 9.1.0/g' "$test_source" > "$w/literal"
cp "$w/literal" "$test_source"
run fail tests/build-test.sh literal-case-assertion
cp "$w/direct" "$test_source"
git -C "$r" add -A
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/check-report" 2>"$w/error" || status=$?
[ "$status" = 0 ] || { cat "$w/error";awk -F '\t' '$1=="result" && $3~/^(blocked|fail)$/' "$w/check-report";exit 1; }
awk -F '\t' '$1=="result" && $2=="test-version-not-literal" && $3=="pass"{found++} END{exit found!=1}' "$w/check-report"
printf 'PASS: policy-test-version-not-literal\n'
