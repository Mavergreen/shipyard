#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-configured-clang-tools-test.sh -- inspect the pinned CMake compiler and LLVM selections without executing them.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 3 ] && [ -d "$2" ] || {
 printf '%s\n' 'usage: configured-clang-tools.sh VERSION_PIN CLANG_PREFIX CMAKE_CACHE' >&2;exit 2;
}
pin=$1;prefix=$(CDPATH='' cd "$2" && pwd -P);cache=$3
w=$(mktemp -d "${TMPDIR:-/tmp}/configured-clang-tools.XXXXXX")
trap 'rm -rf "$w"' EXIT
freeze() { [ -f "$1" ] && [ ! -L "$1" ] && cp "$1" "$2"; }
manifest=$prefix/mavergreen.plist
freeze "$pin" "$w/pin" && freeze "$manifest" "$w/manifest" && freeze "$cache" "$w/cache" || exit 2
version=$(tr -d ' \t\r\n' < "$w/pin") || exit 2
case "$version" in ''|.|..|*[!A-Za-z0-9._-]*)exit 2;;esac
status=0
: > "$w/rows"
result() {
 verdict=$1;subject=$2;reason=$3
 remedy='select the pinned Clang prefix and its LLVM companion tools'
 case "$verdict" in
  pass)remedy=-;;
  fail)[ "$status" = 2 ] || status=1;;
  blocked)status=2;;
 esac
 printf 'result\tclang22-every-host\t%s\t%s\t%s\t%s\n' "$verdict" "$subject" "$reason" "$remedy" >> "$w/rows"
}
reader=$(sh "$SELF/../fetch_stevedore.sh") || exit 2
product=$("$reader" plist get "$w/manifest" product) &&
 identifier=$("$reader" plist get "$w/manifest" identifier) &&
 actual_version=$("$reader" plist get "$w/manifest" version) || exit 2
case "$product" in
 clang22|clang22-cross)
  expected_identifier=$(sh "$SELF/../product-name.sh" identifier "$product") || exit 2
  [ "$identifier" = "$expected_identifier" ] || result fail manifest 'installed manifest identifier differs from the registry';;
 *)result fail manifest 'installed manifest does not identify a registered Clang product';;
esac
[ "$actual_version" = "$version" ] || result fail manifest 'installed manifest version differs from the pin'
bin=$(CDPATH='' cd "$prefix/bin" && pwd -P) || exit 2
tool_in_prefix() {
 entry=$1
 for hop in 1 2 3 4 5 6 7 8;do
  directory=$(CDPATH='' cd "$(dirname "$entry")" && pwd -P) || return 1
  case "$directory/" in "$prefix/"*);;*)return 1;;esac
  entry=$directory/$(basename "$entry")
  if [ ! -L "$entry" ];then [ -f "$entry" ] && [ -x "$entry" ];return;fi
  link=$(readlink "$entry") || return 1
  case "$link" in /*)entry=$link;;*)entry=$directory/$link;;esac
 done
 return 1
}
for mapping in CMAKE_C_COMPILER:clang CMAKE_CXX_COMPILER:clang++ CMAKE_AR:llvm-ar \
 CMAKE_RANLIB:llvm-ranlib CMAKE_NM:llvm-nm CMAKE_STRIP:llvm-strip CMAKE_INSTALL_NAME_TOOL:llvm-install-name-tool;do
 key=${mapping%:*};tool=${mapping#*:}
 if ! selected=$(awk -v key="$key" '
  index($0,key ":")==1 {n++;line=$0;sub(/^[^=]*=/,"",line);print line}
  END{exit !(n==1 && line~/^\//)}
 ' "$w/cache");then
  result blocked "$key" "$key is missing or ambiguous"
  continue
 fi
 selected_bin=$(CDPATH='' cd "$(dirname "$selected")" 2>/dev/null && pwd -P) || selected_bin=
 if [ "$selected_bin" != "$bin" ] || [ "$(basename "$selected")" != "$tool" ];then
  result fail "$key" "$key selects a tool outside the expected pinned Clang selection"
 elif ! tool_in_prefix "$selected";then
  result fail "$key" "$tool escapes the pinned compiler prefix or is unavailable"
 fi
done
cmp -s "$pin" "$w/pin" && cmp -s "$cache" "$w/cache" && cmp -s "$manifest" "$w/manifest" || exit 2
if [ "$status" = 0 ];then
 result pass CMakeCache.txt 'the configured C and C++ compilers and LLVM companion tools match the pinned Clang product'
fi
{
 printf 'schema\tshipyard-policy/v1\n'
 printf 'identity\tclang-release-pin\t%s\n' "$version"
 cat "$w/rows"
 printf 'end\t%s\n' "$(awk 'END{print NR+1}' "$w/rows")"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
