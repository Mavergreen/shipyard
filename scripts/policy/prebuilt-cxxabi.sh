#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-prebuilt-cxxabi-test.sh -- bind the existing Mach-O archive guard to the exact proposed prelink input.
set -eu
LC_ALL=C; export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'policy-prebuilt-cxxabi: %s\n' "$1" >&2; exit 2; }
[ "$#" = 2 ] || blocked 'use ARCHIVE EXPECTED_SHA256'
input=$1;expected=$2
[ -f "$input" ] && [ ! -L "$input" ] || blocked 'select a physical archive'
case "$expected" in ''|*[!a-f0-9]*) blocked 'invalid expected archive SHA-256';; esac
[ "${#expected}" = 64 ] || blocked 'invalid expected archive SHA-256'
w=$(mktemp -d "${TMPDIR:-/tmp}/prebuilt-cxxabi-policy.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$input" > "$w/archive" || blocked 'cannot snapshot the archive'
hash=$(shasum -a 256 < "$w/archive") || blocked 'cannot hash the selected archive'
[ "${hash%% *}" = "$expected" ] || blocked 'the archive differs from the expected SHA-256'
rc=0
sh "$here/../check-prebuilt-cxxabi.sh" "$w/archive" > "$w/native" 2> "$w/error" || rc=$?
cmp -s "$input" "$w/archive" || blocked 'the selected archive changed while being measured'
case "$rc" in
  0)
    printf 'archive SHA-256: %s\n' "$expected" > "$w/expected"
    cmp -s "$w/native" "$w/expected" || blocked 'the native guard reported different archive bytes'
    verdict=pass; reason='archive defines no forbidden C++ runtime machinery'; fix=-;;
  1)
    verdict=fail; reason='archive defines forbidden C++ runtime machinery'
    fix='strip the members or rebuild with the shared runtime';;
  2)
    verdict=blocked; reason='the native guard could not measure the archive completely'
    fix='supply a readable static Mach-O archive';;
  *) blocked 'the native guard did not complete';;
esac
cat "$w/error" >&2
{
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tprelink-static-macho-archive\nidentity\texecution-authority\tnone\n'
  printf 'identity\tarchive-sha256\t%s\n' "$expected"
  printf 'result\tcxxabi-single\t%s\tprelink-archive\t%s\t%s\nend\t4\n' "$verdict" "$reason" "$fix"
} > "$w/report"
sh "$here/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$rc"
