#!/bin/sh
# platform: host-agnostic
# spec: scripts/stage_product.sh -- generated scripts use the supplied volume for all product work.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(CDPATH='' cd "$(mktemp -d "${TMPDIR:-/tmp}/stage-product-target.XXXXXX")" && pwd -P)
trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
STEVEDORE=$(sh "$here/scripts/fetch_stevedore.sh")
export STEVEDORE
INSTALL_LOG="$w/events"
export INSTALL_LOG

volume="$w/test volume"
stage="$w/payload"
scripts="$w/scripts"
product=openssh
product_path="usr/local/mavergreen/$product"
mkdir -p "$stage/$product_path/bin" "$volume/$product_path/bin" "$volume/usr/local/bin" "$w/stubs"
printf 'new\n' > "$stage/$product_path/bin/ssh"
printf 'old\n' > "$volume/$product_path/bin/ssh"
cat > "$volume/usr/local/bin/mavergreen" <<'HELPER'
#!/bin/sh
# spec: tests/stage-product-target-test.sh -- verify the Installer helper receives the target root.
[ "$#" -eq 4 ] && [ "$1" = --root ] && [ "$4" = openssh ] || exit 90
printf '%s %s\n' "$3" "$2" >> "$INSTALL_LOG"
HELPER
chmod 0755 "$volume/usr/local/bin/mavergreen"
cat > "$w/pre-hook" <<'HOOK'
[ -f "$ROOT/usr/local/mavergreen/openssh/bin/ssh" ] || exit 91
printf 'pre %s\n' "$ROOT" >> "$INSTALL_LOG"
[ -z "${PRE_FAIL:-}" ]
HOOK
cat > "$w/post-hook" <<'HOOK'
printf 'post %s\n' "$ROOT" >> "$INSTALL_LOG"
[ -z "$POST_FAIL" ]
HOOK
POST_FAIL=
export POST_FAIL
sh "$here/scripts/stage_product.sh" --stage "$stage" --product "$product" --name OpenSSH \
  --version 1 --scripts-out "$scripts" --requires container-tools --requires 'swift-runtime>=6.1' \
  --preinstall-hook "$w/pre-hook" --postinstall-hook "$w/post-hook"
manifest="$stage/$product_path/mavergreen.plist"
[ "$("$STEVEDORE" plist get "$manifest" requires:0)" = container-tools ] ||
  fail 'the manifest lost its first installer requirement'
[ "$("$STEVEDORE" plist get "$manifest" requires:1)" = 'swift-runtime>=6.1' ] ||
  fail 'the manifest lost its versioned installer requirement'
for requirement in openssh nonexistent-product 'swift-runtime>=6.1-rc1' 'swift-runtime>='; do
  rc=0
  sh "$here/scripts/stage_product.sh" --stage "$stage" --product "$product" --name OpenSSH \
    --version 1 --scripts-out "$w/invalid-scripts" --requires "$requirement" > "$w/bad-requirement" 2>&1 || rc=$?
  [ "$rc" -eq 2 ] && [ ! -e "$w/invalid-scripts" ] ||
    fail "stage_product did not reject requirement '$requirement' before generating scripts"
done
# platform: the generated preinstall uses PlistBuddy on macOS; use the native plist reader for the lookup on Linux.
preinstall="$scripts/preinstall"
if [ ! -x /usr/libexec/PlistBuddy ]; then
  cat > "$w/stubs/PlistBuddy" <<'PLIST'
#!/bin/sh
# spec: tests/stage-product-target-test.sh -- keep Installer requirement logic intact while substituting its plist reader.
[ "$#" -eq 3 ] && [ "$1" = -c ] && [ "$2" = 'Print :version' ] || exit 2
exec "$STEVEDORE" plist get "$3" version
PLIST
  chmod 0755 "$w/stubs/PlistBuddy"
  sed "s@/usr/libexec/PlistBuddy@$w/stubs/PlistBuddy@g" "$preinstall" > "$w/preinstall"
  preinstall="$w/preinstall"
fi
cat > "$w/stubs/rm" <<'SHIM'
#!/bin/sh
# spec: tests/stage-product-target-test.sh -- log accidental deletion without touching any files.
printf 'rm %s\n' "$*" >> "$INSTALL_LOG"
SHIM
chmod 0755 "$w/stubs/rm"

: > "$INSTALL_LOG"
PATH="$w/stubs:$PATH" sh "$scripts/preinstall" /fixture.pkg "$volume"
if PATH="$w/stubs:$PATH" sh "$scripts/postinstall" /fixture.pkg "$volume"; then
  fail 'postinstall without a target succeeded'
fi
[ ! -s "$INSTALL_LOG" ] || fail 'missing target performed work'

ln -s / "$w/boot-alias"
for target in /// "$w/boot-alias" relpath "$w/not-a-volume"; do
  for phase in preinstall postinstall; do
    if PATH="$w/stubs:$PATH" sh "$scripts/$phase" /fixture.pkg "$volume" "$target" > "$w/$phase.out" 2>&1; then
      fail "$phase accepted invalid target $target"
    fi
    grep -q 'invalid target volume' "$w/$phase.out" || fail "$phase did not identify invalid target $target"
  done
done
[ ! -s "$INSTALL_LOG" ] || fail 'invalid target performed work'

escaped="$w/escaped"
outside="$w/outside"
mkdir -p "$escaped/usr/local" "$outside/$product/bin"
printf 'outside\n' > "$outside/$product/bin/ssh"
ln -s "$outside" "$escaped/usr/local/mavergreen"
for phase in preinstall postinstall; do
  if PATH="$w/stubs:$PATH" sh "$scripts/$phase" /fixture.pkg "$escaped" "$escaped" > "$w/escape.out" 2>&1; then
    fail "$phase accepted a product prefix outside the target volume"
  fi
  grep -q 'outside the target volume' "$w/escape.out" || fail "$phase did not identify the escaping prefix"
done
[ ! -s "$INSTALL_LOG" ] || fail 'escaping prefix performed work'

if sh "$preinstall" /fixture.pkg "$volume" "$volume/" > "$w/requirements.out" 2>&1; then
  fail 'preinstall accepted a missing dependency'
fi
grep -q 'OpenSSH needs container-tools installed first' "$w/requirements.out" ||
  fail 'preinstall did not identify the missing dependency'
grep -q 'OpenSSH needs swift-runtime installed first.*Mavergreen/swift/releases/latest' "$w/requirements.out" ||
  fail 'preinstall did not report the second missing dependency with its release URL'
[ ! -s "$INSTALL_LOG" ] || fail 'preinstall ran the helper or hook before checking requirements'
[ -f "$volume/$product_path/bin/ssh" ] || fail 'preinstall removed the outgoing files before checking requirements'
mkdir -p "$volume/usr/local/mavergreen/container-tools" "$volume/usr/local/mavergreen/var/openssh"
touch "$volume/usr/local/mavergreen/container-tools/mavergreen.plist" "$volume/usr/local/mavergreen/var/openssh/state"
mkdir "$volume/usr/local/mavergreen/swift-runtime"
swift_manifest="$volume/usr/local/mavergreen/swift-runtime/mavergreen.plist"
write_version() {
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>version</key><string>%s</string></dict></plist>\n' "$1" > "$swift_manifest"
}
for version in 6.0 6.1-rc1 ''; do
  write_version "$version"
  if sh "$preinstall" /fixture.pkg "$volume" "$volume/" > "$w/requirements.out" 2>&1; then
    fail "preinstall accepted installed version '$version'"
  fi
  grep -q 'OpenSSH needs swift-runtime 6.1 or newer' "$w/requirements.out" ||
    fail "preinstall did not identify the minimum for '$version'"
done
[ ! -s "$INSTALL_LOG" ] || fail 'an insufficient installed version ran the helper or hook'
write_version 6.1
helper="$volume/usr/local/bin/mavergreen"
mv "$helper" "$outside/mavergreen"
ln -s "$outside/mavergreen" "$helper"
for phase in "$preinstall" "$scripts/postinstall"; do
  if PATH="$w/stubs:$PATH" sh "$phase" /fixture.pkg "$volume" "$volume/" > "$w/escape.out" 2>&1; then
    fail "generated ${phase##*/} accepted a helper linked outside the target"
  fi
  grep -q 'helper must be a regular file on the target volume' "$w/escape.out" ||
    fail "generated ${phase##*/} did not identify the escaping helper"
done
[ ! -s "$INSTALL_LOG" ] || fail 'an escaping helper or the product hook ran'
rm "$helper"
mv "$outside/mavergreen" "$helper"
mv "$swift_manifest" "$outside/swift.plist"
ln -s "$outside/swift.plist" "$swift_manifest"
if sh "$preinstall" /fixture.pkg "$volume" "$volume/" > "$w/requirements.out" 2>&1; then
  fail 'preinstall accepted a manifest linked outside the target'
fi
[ ! -s "$INSTALL_LOG" ] || fail 'an escaping requirement ran the helper or hook'
rm "$swift_manifest"
mv "$outside/swift.plist" "$swift_manifest"
if PRE_FAIL=1 sh "$preinstall" /fixture.pkg "$volume" "$volume/" > "$w/pre-failure" 2>&1; then
  fail 'preinstall ignored the product hook status'
fi
grep -q 'preinstall hook failed; the installed version is left in place' "$w/pre-failure" ||
  fail 'preinstall did not report the failed hook'
printf 'unlink %s/\npre %s\nlink %s/\n' "$volume" "$volume" "$volume" > "$w/expected"
cmp "$w/expected" "$INSTALL_LOG" || fail 'failed preinstall must relink outgoing product'
[ -f "$volume/$product_path/bin/ssh" ] || fail 'a failed preinstall hook removed the outgoing payload'
: > "$INSTALL_LOG"
sh "$preinstall" /fixture.pkg "$volume" "$volume/"
printf 'unlink %s/\npre %s\n' "$volume" "$volume" > "$w/expected"
cmp "$w/expected" "$INSTALL_LOG" || fail 'unlink and preinstall hook did not run in order'
[ -f "$volume/usr/local/mavergreen/var/openssh/state" ] || fail 'preinstall removed persisted state'
[ ! -e "$volume/$product_path" ] || fail 'the outgoing target tree was left in place'
[ -f "$stage/$product_path/bin/ssh" ] || fail 'preinstall touched the staged tree'
[ -f "$outside/$product/bin/ssh" ] || fail 'preinstall touched another volume'
cp -R "$stage/$product_path" "$volume/usr/local/mavergreen/"
: > "$INSTALL_LOG"
if POST_FAIL=1 sh "$scripts/postinstall" /fixture.pkg "$volume" "$volume/" > "$w/post-failure" 2>&1; then
  fail 'postinstall ignored the product hook status'
fi
grep -q 'postinstall hook failed' "$w/post-failure" || fail 'postinstall did not report the failed hook'
printf 'link %s/\npost %s\n' "$volume" "$volume" > "$w/expected"
cmp "$w/expected" "$INSTALL_LOG" || fail 'link must precede the postinstall hook, with no off-volume slimming'
[ -f "$volume/$product_path/bin/ssh" ] || fail 'a failed postinstall hook removed the installed payload'
printf 'PASS: stage-product-target\n'
