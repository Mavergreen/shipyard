#!/bin/sh
# platform: host-agnostic
# spec: scripts/objc-exceptions.sh header -- the list it prints for a binary is the --exceptions list the compat guard
#       hands the analyzer for that binary, byte for byte, in every case: none matches, one, several, a glob, and each
#       refusal (absent, escaping, absolute, symlinked evidence), where both exit 4. The Mach-O readers and the
#       analyzer are stubbed as in tests/compat-guard-exemptions-test.sh; the stub records what it was given.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/objc-exceptions-test.XXXXXX")" && pwd -P)"; trap 'rm -rf "$w"' EXIT
mkdir -p "$w/scripts/lib" "$w/bin" "$w/repo/compat" "$w/root/bin" "$w/root/libexec/x" "$w/reference/objc"
cp "$here/../scripts/lib/mach-nm.sh" "$w/scripts/lib/"
for s in assert_binary_compatible.sh sdk-pins.sh deviations.sh deviation-reason.sh objc-exceptions.sh \
         objc-reference-dir.sh fetch_drydock.sh objc-compat.sh; do
  cp "$here/../scripts/$s" "$w/scripts/"
done
printf 'cat "$1"\n' > "$w/scripts/macho-slices.sh"
printf '#!/bin/sh\necho "0000000000000000000000000000000000000000000000000000000000000000  $3"\n' > "$w/bin/shasum"
printf '#!/bin/sh\nexit 0\n' > "$w/bin/nm"
# platform: the stub keeps the --exceptions file it was given, and an empty one when it was given none
cat > "$w/bin/objc-compat" <<'EOF'
#!/bin/sh
: > "$(dirname "$0")/given"
while [ $# -gt 0 ]; do
  case "$1" in --report) rep=$2 ;; --exceptions) cp "$2" "$(dirname "$0")/given" ;; esac
  shift 2
done
printf '{"schema": 1, "mode": "strict", "complete_within_boundary": true, "findings": []}\n' > "$rep"
EOF
chmod +x "$w/bin/shasum" "$w/bin/nm" "$w/bin/objc-compat"
PATH="$w/bin:$PATH"; NM="$w/bin/nm"; OBJC_COMPAT="$w/bin/objc-compat"; export PATH NM OBJC_COMPAT
unset MAVERICKS_ALLOW_ARCHS MAVERICKS_ALLOW_SELECTORS MAVERICKS_POST_10_9_SELECTORS MAVERICKS_ALLOW_GUARDED_WEAK \
  MAVERGREEN_OBJC_BUILD_EVIDENCE MAVERGREEN_OBJC_PROVIDER_PREFIX MAVERGREEN_OBJC_SOURCE_RECEIPT MAVERGREEN_OBJC_REPORT_DIR \
  MAVERGREEN_OBJC_SOURCE_ROOT MAVERGREEN_OBJC_CRATE_SOURCES MAVERGREEN_OBJC_SDK_ROOT MAVERGREEN_OBJC_ROOT_KIND \
  MAVERGREEN_OBJC_LINK_MAP MAVERGREEN_OBJC_OBJECT_DIRS MAVERGREEN_OBJC_DSYM
MAVERGREEN_OBJC_STRICT=1 MAVERICKS_DEVIATIONS_ROOT="$w/repo" MAVERGREEN_OBJC_ROOT="$w/root"
export MAVERGREEN_OBJC_STRICT MAVERICKS_DEVIATIONS_ROOT MAVERGREEN_OBJC_ROOT
echo 'x86_64 EXECUTE 10.9 10.9' > "$w/root/bin/launch"
echo 'x86_64 EXECUTE 10.9 10.9' > "$w/root/libexec/x/helper"
echo '{}' > "$w/repo/compat/a.json"; echo '{}' > "$w/repo/compat/b.json"; echo '{}' > "$w/outside.json"
ln -s "$w/outside.json" "$w/repo/compat/link.json"
ok=0
# spec: header -- same LABEL WANT_RC REL DECLARATIONS: objc-exceptions.sh and the guard agree on REL, and exit WANT_RC
same() {
  label=$1 want=$2 rel=$3
  printf '## Conformance deviations\n%s\n' "$4" > "$w/repo/INGREDIENTS.md"
  src=0; sh "$w/scripts/objc-exceptions.sh" "$w/repo" "$rel" > "$w/printed" 2>"$w/printed.err" || src=$?
  : > "$w/bin/given"; grc=0; sh "$w/scripts/assert_binary_compatible.sh" "$w/root/$rel" > "$w/guard.out" 2>&1 || grc=$?
  [ "$src" -eq "$want" ] || { echo "FAIL ($label): objc-exceptions.sh exit $src, want $want"; cat "$w/printed.err"; exit 1; }
  if [ "$want" -eq 0 ]; then
    [ "$grc" -eq 0 ] || { echo "FAIL ($label): the guard exit $grc, want 0"; cat "$w/guard.out"; exit 1; }
    cmp -s "$w/printed" "$w/bin/given" || { echo "FAIL ($label): the guard handed the analyzer another list:";
      diff "$w/printed" "$w/bin/given"; exit 1; }
  else
    [ "$grc" -eq 4 ] || { echo "FAIL ($label): the guard exit $grc, want 4"; cat "$w/guard.out"; exit 1; }
  fi
  ok=$((ok+1))
}
tab="$(printf '\t')"
same 'no declaration' 0 bin/launch ''
same 'another artifact' 0 bin/launch '- objc-api:bin/other: evidence=compat/a.json#r1 reviewed'
same 'one record' 0 bin/launch '- objc-api:bin/launch: evidence=compat/a.json#r1 reviewed once'
[ "$(cat "$w/printed")" = "$w/repo/compat/a.json${tab}r1${tab}reviewed once" ] || {
  echo "FAIL (one record): printed '$(cat "$w/printed")'"; exit 1; }
same 'two records, two files' 0 bin/launch '- objc-api:bin/launch: evidence=compat/a.json#r1 first
- objc-api:bin/launch: evidence=compat/b.json#r2 second'
[ "$(wc -l < "$w/printed" | tr -d ' ')" = 2 ] || { echo "FAIL (two records): $(cat "$w/printed")"; exit 1; }
same 'a glob, one level deeper' 0 libexec/x/helper '- objc-api:libexec/*/helper: evidence=compat/a.json#r3 by glob'
same 'absent evidence' 4 bin/launch '- objc-api:bin/launch: evidence=compat/missing.json#r1 reviewed'
same 'escaping evidence' 4 bin/launch '- objc-api:bin/launch: evidence=../outside.json#r1 reviewed'
same 'absolute evidence' 4 bin/launch "- objc-api:bin/launch: evidence=$w/outside.json#r1 reviewed"
same 'symlinked evidence' 4 bin/launch '- objc-api:bin/launch: evidence=compat/link.json#r1 reviewed'
same 'a malformed declaration' 4 bin/launch '- objc-api:bin/launch: reviewed with no evidence'
echo "PASS: objc-exceptions ($ok cases: the script and the guard give the same list)"
