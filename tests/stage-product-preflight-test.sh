#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/stage-preflight.XXXXXX")"
trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
stage() {
  sh "$here/../scripts/stage_product.sh" --stage "$w/stage" --product openssh \
    --name OpenSSH --version 1 --scripts-out "$w/scripts" "$@" \
    --preinstall-hook "$w/ordinary"
}
v="$w/test volume"
mg="$v/usr/local/mavergreen"
mkdir -p "$w/stage/usr/local/mavergreen/openssh/bin" "$mg/openssh/bin" "$mg/bin" "$v/usr/local/bin"
echo new > "$w/stage/usr/local/mavergreen/openssh/bin/ssh"
echo old > "$w/original"
cp "$w/original" "$mg/openssh/bin/ssh"
ln -s ../openssh/bin/ssh "$mg/bin/ssh"
cat > "$v/usr/local/bin/mavergreen" <<'HELPER'
#!/bin/sh
echo "$3" >> "$2/events"
[ "$3" = unlink ] || exit 1
rm "$2/usr/local/mavergreen/bin/ssh"
HELPER
chmod +x "$v/usr/local/bin/mavergreen"
echo 'echo ordinary >> "$ROOT/events"' > "$w/ordinary"
printf '[ ! -f "$ROOT/refuse" ] || exit 1\nexit 0' > "$w/check"
check_no_target() {
  expected="$1"; shift
  rc=0
  sh "$w/scripts/preinstall" /x.pkg "$v/" "$@" 2>"$w/err" || rc=$?
  [ "$rc" -eq "$expected" ] || fail "missing target expected status $expected, got $rc"
  grep -q 'no target volume' "$w/err" || fail "missing target diagnostic"
}
stage
check_no_target 0
check_no_target 0 ""
stage --preflight-hook "$w/check"
check_no_target 1
check_no_target 1 ""
touch "$v/refuse"
if sh "$w/scripts/preinstall" /x.pkg "$v/" "$v/" 2>"$w/err"; then fail "refusal ignored"; fi
grep -q 'preflight hook failed' "$w/err" || fail "missing preflight diagnostic"
[ ! -e "$v/events" ] || fail "refusal ran the helper or ordinary hook"
cmp "$w/original" "$mg/openssh/bin/ssh" || fail "old payload changed"
[ "$(readlink "$mg/bin/ssh")" = ../openssh/bin/ssh ] || fail "old link changed"
rm "$v/refuse"
sh "$w/scripts/preinstall" /x.pkg "$v/" "$v/"
printf 'unlink\nordinary\n' > "$w/expected"
cmp "$w/expected" "$v/events" || fail "successful preflight changed install order"
[ ! -e "$mg/openssh" ] || fail "successful preflight bypassed removal"
echo ')' > "$w/broken"
if stage --preflight-hook "$w/broken" 2>"$w/err"; then fail "invalid hook accepted"; fi
if stage --preflight-hook "" 2>"$w/err"; then fail "empty hook path accepted"; fi
echo "PASS: preflight refusal preserves payload and links before unlink"
