#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/maintainer-test-capture.sh -- require the exact installed receipt and all planned on-box suites.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-capture.XXXXXX");trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: policy-maintainer-capture: %s\n' "$*" >&2;exit 1; }
cat > "$w/receipt" <<'RECEIPT'
package-id: dev.mavergreen.mavericks-shipyard
version: 1.0.1003
volume: /
location:
install-time: 1790000000
RECEIPT
receipt() {
 awk -v identifier=dev.mavergreen.mavericks-shipyard -v version=1.0.1003 \
  -f "$here/scripts/policy/maintainer-receipt.awk" "$1"
}
receipt "$w/receipt" || fail 'the native receipt format was rejected'
sed 's/^version: .*/version: 1.0.1004/' "$w/receipt" > "$w/wrong-version"
if receipt "$w/wrong-version";then fail 'a different installed version was accepted';fi
sed 's|^volume: .*|volume: /Volumes/Other|' "$w/receipt" > "$w/other-volume"
if receipt "$w/other-volume";then fail 'a different volume was accepted';fi
cat "$w/receipt" "$w/receipt" > "$w/duplicate"
if receipt "$w/duplicate";then fail 'duplicate receipt facts were accepted';fi
printf 'tests/one-test.sh\ntests/two.bats\n' > "$w/selected"
printf 'PASS tests/one-test.sh\nPASS tests/two.bats\nmaintainer-tests 10.9: 2 passed, 0 failed, 0 skipped\n' > "$w/output"
results() {
 awk -v box=10.9 -v execution="$1" -f "$here/scripts/policy/maintainer-results.awk" "$w/selected" "$2"
}
results 0 "$w/output" > "$w/passes" || fail 'complete passing output rejected'
awk -F '\t' '$1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="pass" {seen[$4]++}
END{exit seen["10.9:tests/one-test.sh"]!=1 || seen["10.9:tests/two.bats"]!=1}' "$w/passes" || fail 'did not report each suite'
sed 's/PASS tests\/two.bats/SKIP tests\/two.bats (unavailable)/;s/2 passed, 0 failed, 0 skipped/1 passed, 0 failed, 1 skipped/' "$w/output" > "$w/skipped"
status=0;results 1 "$w/skipped" > "$w/fails" || status=$?
[ "$status" = 1 ] && awk -F '\t' '$3=="fail" && $4=="10.9:tests/two.bats"{found=1} END{exit !found}' "$w/fails" ||
 fail 'required skip did not appear as failed evidence'
if results 0 "$w/skipped" > /dev/null;then fail 'exit zero hid a required skip';fi
sed '/PASS tests\/two.bats/d' "$w/output" > "$w/truncated"
if results 0 "$w/truncated" > /dev/null;then fail 'missing suite was accepted';fi
sed 's|tests/two.bats|tests/other.bats|' "$w/output" > "$w/incorrect"
if results 0 "$w/incorrect" > /dev/null;then fail 'unrequested suite was accepted';fi
if results 1 "$w/output" > /dev/null;then fail 'all passing rows hid a failed runner';fi
capture=$here/scripts/policy/maintainer-test-capture.sh
r=$w/source
git init -q "$r"
git -C "$r" config user.email t@example.invalid
git -C "$r" config user.name t
mkdir -p "$r/scripts/lib" "$r/tests"
cp "$here/scripts/maintainer-tests.sh" "$here/scripts/run-repo-tests.sh" "$r/scripts/"
cp "$here/scripts/lib/maintainer-test-catalog.awk" "$r/scripts/lib/"
printf '#!/bin/sh\nprintf "dev.mavergreen.mavericks-shipyard\\n"\n' > "$r/scripts/product-name.sh"
printf '10.9 tests/first-test.sh\ngolden-gate tests/second-test.sh\n' > "$r/tests/maintainer-tests"
printf '#!/bin/sh\n[ "$SHIPYARD_ON_TARGET" = 1 ]\n' > "$r/tests/first-test.sh"
cp "$r/tests/first-test.sh" "$r/tests/second-test.sh"
git -C "$r" add -A
git -C "$r" commit -qm base
previous=$(git -C "$r" rev-parse HEAD)
printf 'second revision\n' > "$r/scripts/native-input"
git -C "$r" add -A
git -C "$r" commit -qm native
git -C "$r" tag v0.0.1
capture_on_box() {
 sh "$capture" --root "$r" --previous "$previous" --version "$1" --box "$2" --out "$w/$3"
}
case "$(uname -s)" in
 Linux)
  status=0;capture_on_box v0.0.1 10.9 linux > "$w/linux.log" 2>&1 || status=$?
  [ "$status" = 2 ] && [ ! -e "$w/linux" ] && grep -F 'require the selected Mac host' "$w/linux.log" >/dev/null ||
   fail 'Linux was accepted as a maintainer box';;
 Darwin)
  # platform: guarded macOS-only call -- read the real receipt and version on a Darwin host.
  installed=$(/usr/sbin/pkgutil --pkg-info dev.mavergreen.mavericks-shipyard 2>/dev/null | awk '$1=="version:" {print $2}')
  # platform: guarded macOS-only call -- this branch runs only on Darwin.
  host_version=$(/usr/bin/sw_vers -productVersion)
  box=$(printf '%s\n' "$host_version" | awk '/^10[.]9([.][0-9]+)?$/ {print "10.9";next} $0+0>=11 {print "golden-gate"}')
  if [ -n "$box" ] && printf '%s\n' "$installed" | grep -E '^[0-9]+[.][0-9]+[.][0-9]+$' >/dev/null;then
   git -C "$r" tag "v$installed"
   capture_on_box "v$installed" "$box" native || fail 'real receipt and harmless on-box fixture did not produce a report'
   sh "$here/scripts/policy/format.sh" validate "$w/native"
   awk -F '\t' -v box="$box" '$1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="pass" && index($4,box ":")==1 {n++}
    END{exit n!=1}' "$w/native" || fail 'real-receipt fixture omitted the selected suite'
   status=0;capture_on_box v0.0.1 "$box" wrong > "$w/wrong.log" 2>&1 || status=$?
   [ "$status" = 2 ] && [ ! -e "$w/wrong" ] && grep -F 'exact version is not installed' "$w/wrong.log" >/dev/null ||
    fail 'a different installed version was accepted by the regular capture entry point'
  fi;;
esac
printf 'PASS: policy-maintainer-capture\n'
