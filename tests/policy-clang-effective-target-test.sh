#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/clang-effective-target.sh -- inspect the resolved code-generation triple in both driver modes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/clang-effective-target-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
checker=$here/scripts/policy/clang-effective-target.sh
mkdir -p "$w/compiler/bin"
cat > "$w/compiler/bin/clang" <<'DRIVER'
#!/bin/sh
[ -z "${CCC_OVERRIDE_OPTIONS-}${MACOSX_DEPLOYMENT_TARGET-}${SDKROOT-}" ] || exit 9
triple=x86_64-apple-macosx10.9.0
case "${1-}:${0##*/}:${FIXTURE_MODE-}" in
 --no-default-config:clang++:mixed) triple=x86_64-apple-macosx10.9;;
 --no-default-config:clang++:different) triple=x86_64-unknown-linux-gnu;;
 --no-default-config:clang++:missing) exit 0;;
 --no-default-config:clang++:duplicate) printf ' "/cc1" "-cc1" "-triple" "%s"\n' "$triple";;
 *:wrong-floor) triple=x86_64-apple-macosx10.10.0;;
esac
printf 'Target: misleading-raw-driver-triple\n'
printf ' "/cc1" "-cc1" "-triple" "%s"\n' "$triple"
DRIVER
cp "$w/compiler/bin/clang" "$w/compiler/bin/clang++"
chmod 755 "$w/compiler/bin/clang" "$w/compiler/bin/clang++"
CCC_OVERRIDE_OPTIONS=bad MACOSX_DEPLOYMENT_TARGET=11.0 SDKROOT=/ambient sh "$checker" "$w/compiler" > "$w/report"
grep -Fq "$(printf 'clang++\tx86_64-apple-macosx10.9.0\tx86_64-apple-macosx10.9.0')" "$w/report"
FIXTURE_MODE=mixed sh "$checker" "$w/compiler" > "$w/report"
grep -Fq "$(printf 'clang++\tx86_64-apple-macosx10.9.0\tx86_64-apple-macosx10.9')" "$w/report"
for mode in different wrong-floor missing duplicate;do
 status=0
 FIXTURE_MODE=$mode sh "$checker" "$w/compiler" > "$w/report" 2> "$w/error" || status=$?
 case "$mode" in
  different|wrong-floor) [ "$status" = 1 ] && grep -q 'expected Mavericks x86_64' "$w/error";;
  *) [ "$status" = 2 ] && grep -q 'cannot read' "$w/error";;
 esac || { cat "$w/error" >&2;printf 'FAIL: %s returned %s\n' "$mode" "$status" >&2;exit 1; }
done
printf 'PASS: policy-clang-effective-target\n'
