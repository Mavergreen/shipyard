#!/bin/sh
# platform: host-agnostic
#   usage: smoke-key-test.sh
#          smoke-key.sh gives two builds of one tree the same key when they differ only in the run's
#          version (metadata, XML plist strings, the base component's version directory) and their
#          mtimes, and a different key for any other difference, a version inside a binary included.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
K="$here/../scripts/smoke-key.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/smoke-key.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: smoke-key: $*"; exit 1; }
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || fail "no stevedore"

# platform: mk OUT VERSION BUNDLEVERSION BASE MTIME [VARIANT] builds a product pkg the way the family's
#           are: a dev.mavergreen.base component under .base/BASE and the product's, whose updater
#           bundle and mavergreen.plist carry VERSION; VARIANT changes one other thing.
mk() {
  out=$1 v=$2 bv=$3 base=$4 mt=$5 var=${6:-}
  d="$w/b.$$.$(basename "$out")"; rm -rf "$d"
  mkdir -p "$d/base/usr/local/mavergreen/.base/$base" "$d/base-scripts" \
    "$d/root/usr/local/mavergreen/w/bin" "$d/root/Library/Application Support/Mavergreen/w-updater.app/Contents/MacOS" "$d/scripts"
  printf '#!/bin/sh\necho mavergreen\n' > "$d/base/usr/local/mavergreen/.base/$base/mavergreen"
  printf '#!/bin/sh\nexit 0\n' > "$d/base-scripts/postinstall"
  printf '#!/bin/sh\necho w\n' > "$d/root/usr/local/mavergreen/w/bin/w"
  chmod 755 "$d/base/usr/local/mavergreen/.base/$base/mavergreen" "$d/base-scripts/postinstall" "$d/root/usr/local/mavergreen/w/bin/w"
  ln -s w "$d/root/usr/local/mavergreen/w/bin/w2"
  printf '#!/bin/sh\nexit 0\n' > "$d/scripts/preinstall"; chmod 755 "$d/scripts/preinstall"
  printf 'updater' > "$d/root/Library/Application Support/Mavergreen/w-updater.app/Contents/MacOS/w-updater"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n  <key>CFBundleIdentifier</key>\n  <string>dev.mavergreen.w.updater</string>\n  <key>CFBundleShortVersionString</key>\n  <string>%s</string>\n  <key>CFBundleVersion</key>\n  <string>%s</string>\n</dict>\n</plist>\n' "$v" "$bv" \
    > "$d/root/Library/Application Support/Mavergreen/w-updater.app/Contents/Info.plist"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n  <key>identifier</key>\n  <string>dev.mavergreen.w</string>\n  <key>version</key>\n  <string>%s</string>\n</dict>\n</plist>\n' "$v" \
    > "$d/root/usr/local/mavergreen/w/mavergreen.plist"
  case "$var" in
    (binary-version) printf 'built as %s\n' "$v" > "$d/root/usr/local/mavergreen/w/bin/version.dat" ;;
    (binary-plist) printf 'bplist00%s' "$v" > "$d/root/usr/local/mavergreen/w/data.plist" ;;
    (byte) printf '#!/bin/sh\necho W\n' > "$d/root/usr/local/mavergreen/w/bin/w" ;;
    (mode) chmod 700 "$d/root/usr/local/mavergreen/w/bin/w" ;;
    (link) rm "$d/root/usr/local/mavergreen/w/bin/w2"; ln -s ../w "$d/root/usr/local/mavergreen/w/bin/w2" ;;
    (script) printf '#!/bin/sh\nexit 1\n' > "$d/scripts/preinstall" ;;
    (base-file) printf '#!/bin/sh\necho other\n' > "$d/base/usr/local/mavergreen/.base/$base/mavergreen" ;;
    (min-os) ;;
    ('') ;;
    (*) fail "unknown variant $var" ;;
  esac
  [ -f "$d/root/usr/local/mavergreen/w/bin/version.dat" ] || printf 'built\n' > "$d/root/usr/local/mavergreen/w/bin/version.dat"
  "$SD" component --root "$d/base" --identifier dev.mavergreen.base --version "$base" --install-location / \
    --mtime "$mt" --scripts "$d/base-scripts" --out "$d/base.pkg" > /dev/null || fail "stevedore: base component"
  "$SD" component --root "$d/root" --identifier dev.mavergreen.w --version "$v" --install-location / \
    --mtime "$mt" --scripts "$d/scripts" --out "$d/w.pkg" > /dev/null || fail "stevedore: product component"
  min=10.9.5; [ "$var" != min-os ] || min=10.10
  cat > "$d/Distribution" <<EOF
<?xml version="1.0" encoding="utf-8" standalone="yes"?>
<installer-gui-script minSpecVersion="1">
    <title>w for Mavericks $v</title>
    <allowed-os-versions><os-version min="$min"/></allowed-os-versions>
    <options customize="never" require-scripts="true" hostArchitectures="x86_64"/>
    <choices-outline><line choice="default"><line choice="dev.mavergreen.base"/><line choice="dev.mavergreen.w"/></line></choices-outline>
    <choice id="default"/>
    <choice id="dev.mavergreen.base" visible="false"><pkg-ref id="dev.mavergreen.base"/></choice>
    <choice id="dev.mavergreen.w" visible="false"><pkg-ref id="dev.mavergreen.w"/></choice>
    <pkg-ref id="dev.mavergreen.base" version="$base">#base.pkg</pkg-ref>
    <pkg-ref id="dev.mavergreen.w" version="$v">#w.pkg</pkg-ref>
    <pkg-ref id="dev.mavergreen.w"><bundle-version><bundle CFBundleShortVersionString="$v" CFBundleVersion="$bv" id="dev.mavergreen.w.updater" path="Library/Application Support/Mavergreen/w-updater.app"/></bundle-version></pkg-ref>
</installer-gui-script>
EOF
  "$SD" product --distribution "$d/Distribution" --package "$d/base.pkg" --package "$d/w.pkg" --mtime "$mt" --out "$out" > /dev/null \
    || fail "stevedore: product"
}
key() { sh "$K" "$@" 2>"$w/err" || fail "smoke-key.sh $*: $(cat "$w/err")"; }

mk "$w/pr.pkg" 1.0-mavericks.1 1.0.1 1.0.900 1700000000
mk "$w/main.pkg" 1.0-mavericks.2 1.0.2 1.0.900 1700000500
a="$(key "$w/pr.pkg")"
printf '%s\n' "$a" | grep -Eqx '[0-9a-f]{64}' || fail "prints one sha256: $a"
[ "$(key "$w/main.pkg")" = "$a" ] || fail "one tree built as .1 and .2, at different mtimes, has one key"
echo "ok: a build differing only in its version and mtimes has the same key"

mk "$w/base.pkg" 1.0-mavericks.2 1.0.2 1.0.901 1700000500
[ "$(key "$w/base.pkg")" = "$a" ] || fail "the base component's version directory is normalised"
mk "$w/basefile.pkg" 1.0-mavericks.2 1.0.2 1.0.901 1700000500 base-file
[ "$(key "$w/basefile.pkg")" != "$a" ] || fail "a base component whose helper changed has another key"
echo "ok: the base component's version directory is normalised, its files are not"

for c in binary-version byte mode link script min-os; do
  mk "$w/$c-1.pkg" 1.0-mavericks.1 1.0.1 1.0.900 1700000000 "$c"
  mk "$w/$c-2.pkg" 1.0-mavericks.2 1.0.2 1.0.900 1700000500 "$c"
  b="$(key "$w/$c-2.pkg")"
  [ "$b" != "$a" ] || fail "$c: a different build must have a different key"
  case "$c" in
    (binary-version) [ "$(key "$w/$c-1.pkg")" != "$b" ] || fail "a version inside a payload file is never rewritten" ;;
    (*) [ "$(key "$w/$c-1.pkg")" = "$b" ] || fail "$c: the same variant at two versions has one key" ;;
  esac
done
mk "$w/bp-1.pkg" 1.0-mavericks.1 1.0.1 1.0.900 1700000000 binary-plist
mk "$w/bp-2.pkg" 1.0-mavericks.2 1.0.2 1.0.900 1700000500 binary-plist
[ "$(key "$w/bp-1.pkg")" != "$(key "$w/bp-2.pkg")" ] || fail "a plist that is not XML is hashed as it is"
echo "ok: any other difference, a version inside a binary or a binary plist included, changes the key"

mk "$w/two.pkg" 1.0-mavericks.1 1.0.1 1.0.900 1700000000 byte
[ "$(key "$w/pr.pkg" "$w/two.pkg")" = "$(key "$w/two.pkg" "$w/pr.pkg")" ] || fail "PKGs in any order have one key"
[ "$(key "$w/pr.pkg" "$w/two.pkg")" != "$a" ] || fail "a second pkg changes the key"
echo "ok: several pkgs have one key, in any order"

SMOKE_KEY_LINES="$w/lines" key "$w/pr.pkg" > /dev/null
grep -q '^meta Distribution$' "$w/lines" || fail "SMOKE_KEY_LINES has the metadata: $(head -3 "$w/lines")"
grep -q '<title>w for Mavericks @VERSION:dev.mavergreen.w@</title>' "$w/lines" || fail "the Distribution's version is a placeholder"
grep -q 'CFBundleVersion="@BUNDLEVERSION:dev.mavergreen.w@"' "$w/lines" || fail "the bundle version is a placeholder"
grep -q '^file ./usr/local/mavergreen/.base/@BASE@/mavergreen ' "$w/lines" || fail "the base directory is a placeholder"
grep -q '^link ./usr/local/mavergreen/w/bin/w2 w$' "$w/lines" || fail "a symlink is its target"
grep -q '^script dev.mavergreen.w ./preinstall ' "$w/lines" || fail "a script is hashed"
echo "ok: SMOKE_KEY_LINES shows what was hashed"

printf 'not a pkg' > "$w/bad.pkg"
rc=0; out="$(sh "$K" "$w/pr.pkg" "$w/bad.pkg" 2>/dev/null)" || rc=$?
[ "$rc" = 1 ] && [ -z "$out" ] || fail "an unreadable pkg exits 1 and prints nothing: rc=$rc out=$out"
rc=0; sh "$K" > /dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || fail "no PKG is a usage error: rc=$rc"
echo "ok: an unreadable pkg prints no key"
