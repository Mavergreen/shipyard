#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/uninstall-complete.md -- isolated alternate-volume uninstall distinguishes malformed manifest entries from the end of a list.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/uninstall-path-types.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/tools"
V=$w/volume
T=$V/usr/local/mavergreen
export V
cat > "$w/tools/pkgutil" <<'SH'
#!/bin/sh
[ "$1" = --volume ] && [ "$2" = "$V" ] || { : > "$V/foreign-receipt-call"; exit 2; }
printf '%s\n' "$3" >> "$V/receipt-calls"
case "$3" in
 --pkgs) printf '%s\n' dev.mavergreen.fixture;;
 --forget) [ "$4" = dev.mavergreen.fixture ] || exit 2;printf '%s\n' "$4" >> "$V/forgot";;
 *)exit 2;;
esac
SH
chmod +x "$w/tools/pkgutil"
cat > "$w/tools/launchctl" <<'SH'
#!/bin/sh
: > "$V/host-service-call"
exit 2
SH
cp "$w/tools/launchctl" "$w/tools/sudo"
chmod +x "$w/tools/launchctl" "$w/tools/sudo"
PATH=$w/tools:$PATH;export PATH
fail() { printf 'FAIL: %s\n' "$*" >&2;cat "$w/error" >&2;exit 1; }
manifest() {
 mkdir -p "$T/fixture" "$T/var/fixture" "$V/etc"
 identifier='<key>identifier</key><string>dev.mavergreen.fixture</string>'
 if [ "$#" = 2 ]; then identifier=$2; fi
 cat > "$T/fixture/mavergreen.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>fixture</string>
$identifier
$1
</dict></plist>
PLIST
}
uninstall() {
 want=$1; receipt=${2:-forget}; rc=0
 sh "$here/scripts/mavergreen.sh" --root "$V" uninstall fixture > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || fail "uninstall exited $rc, expected $want"
 [ ! -e "$T/fixture" ] && [ ! -e "$T/var/fixture" ] || fail 'later product cleanup stopped'
 [ ! -e "$V/foreign-receipt-call" ] && [ ! -e "$V/host-service-call" ] || fail 'alternate-root uninstall reached an outside receipt or host service'
 if [ "$receipt" = forget ]; then
   grep -Fxq dev.mavergreen.fixture "$V/forgot" || fail 'later receipt cleanup stopped'
 else
   [ ! -e "$V/receipt-calls" ] && [ ! -e "$V/forgot" ] || fail 'invalid identifier was sent to the receipt reader'
 fi
 rm -f "$V/forgot" "$V/receipt-calls"
}
exercise_reader() {
 manifest '<key>outside</key><array><string>etc/first</string><dict/><string>etc/second</string><integer>7</integer></array><key>generated</key><array><string>etc/generated</string></array>'
 : > "$V/etc/first";: > "$V/etc/second";: > "$V/etc/generated";: > "$V/7"
 uninstall 1
 [ ! -e "$V/etc/first" ] && [ ! -e "$V/etc/second" ] && [ ! -e "$V/etc/generated" ] || fail 'later valid paths were not removed'
 [ -f "$V/7" ] || fail 'an integer entry was treated as a path'
 grep -Fq 'outside entry 1 is not a string' "$w/error" || fail 'missing diagnostic for the dictionary'
 grep -Fq 'outside entry 3 is not a string' "$w/error" || fail 'missing diagnostic for the integer'
 manifest '<key>outside</key><dict><key>0</key><string>etc/first</string></dict>'
 : > "$V/etc/first"
 uninstall 1
 [ -f "$V/etc/first" ] || fail 'a numeric dictionary key was treated as an array entry'
 grep -Fq 'outside must be an array' "$w/error" || fail 'missing diagnostic for the non-array'
 manifest '<key>outside</key><array/><key>generated</key><array><string>etc/trail&#10;</string></array>'
 trail_name='trail
'
 : > "$V/etc/$trail_name";: > "$V/etc/trail"
 uninstall 0
 [ ! -e "$V/etc/$trail_name" ] && [ -e "$V/etc/trail" ] || fail 'a truncated string path selected the wrong file'
 manifest ''
 uninstall 0
 mkdir -p "$V/Library/LaunchDaemons"
 : > "$V/Library/LaunchDaemons/dev.mavergreen.fixture.plist"
 manifest '<key>outside</key><array><string>Library/LaunchDaemons/dev.mavergreen.fixture.plist</string></array>' ''
 uninstall 1 skip
 [ ! -e "$V/Library/LaunchDaemons/dev.mavergreen.fixture.plist" ] || fail 'missing receipt identifier stopped alternate-root file removal'
 grep -Fq 'missing or invalid installed package identifier' "$w/error" || fail 'missing identifier diagnostic'
 manifest '' '<key>identifier</key><integer>7</integer>'
 uninstall 1 skip
 grep -Fq 'missing or invalid installed package identifier' "$w/error" || fail 'non-string identifier diagnostic'
 mkdir -p "$T/var/mavergreen/selections"
 printf '%s\n' fixture > "$T/var/mavergreen/selections/7"
 manifest '<key>group</key><integer>7</integer><key>generated</key><array><string>etc/generated</string></array>'
 : > "$V/etc/generated"
 uninstall 1
 [ ! -e "$V/etc/generated" ] && grep -Fxq fixture "$T/var/mavergreen/selections/7" || fail 'a malformed group affected unrelated selection or valid cleanup'
 grep -Fq 'manifest group is invalid' "$w/error" || fail 'invalid group diagnostic'
}
if [ -x /usr/libexec/PlistBuddy ]; then
 MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy;export MAVERGREEN_PLISTBUDDY
 exercise_reader
fi
MAVERGREEN_PLISTBUDDY=$w/no-plistbuddy;export MAVERGREEN_PLISTBUDDY
STEVEDORE=$(sh "$here/scripts/fetch_stevedore.sh");export STEVEDORE
exercise_reader
printf 'PASS: policy-uninstall-path-types\n'
