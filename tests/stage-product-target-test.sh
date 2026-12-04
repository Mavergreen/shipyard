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
HOOK
cat > "$w/post-hook" <<'HOOK'
printf 'post %s\n' "$ROOT" >> "$INSTALL_LOG"
[ -z "$POST_FAIL" ]
HOOK
POST_FAIL=
export POST_FAIL
sh "$here/scripts/stage_product.sh" --stage "$stage" --product "$product" --name OpenSSH \
  --version 1 --scripts-out "$scripts" --requires container-tools --preinstall-hook "$w/pre-hook" --postinstall-hook "$w/post-hook"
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

if sh "$scripts/preinstall" /fixture.pkg "$volume" "$volume/" > "$w/requirements.out" 2>&1; then
  fail 'preinstall accepted a missing dependency'
fi
grep -q 'OpenSSH needs container-tools installed first' "$w/requirements.out" ||
  fail 'preinstall did not identify the missing dependency'
[ ! -s "$INSTALL_LOG" ] || fail 'preinstall ran the helper or hook before checking requirements'
[ -f "$volume/$product_path/bin/ssh" ] || fail 'preinstall removed the outgoing files before checking requirements'
mkdir -p "$volume/usr/local/mavergreen/container-tools" "$volume/usr/local/mavergreen/var/openssh"
touch "$volume/usr/local/mavergreen/container-tools/mavergreen.plist" "$volume/usr/local/mavergreen/var/openssh/state"
sh "$scripts/preinstall" /fixture.pkg "$volume" "$volume/"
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
