#!/bin/sh
# platform: host-agnostic
#   usage: local-preset-names.sh --root ROOT --out NEW_REPORT [--cmake COMMAND]
# spec: tests/policy-local-preset-names-test.sh -- ask the native preset reader without configuring a project or exporting private names.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
root=;out=;engine=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in --root)root=$2;;--out)out=$2;;--cmake)engine=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P)
out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-local-preset-names.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
observe() {
 for input in CMakePresets.json CMakeUserPresets.json;do
  if [ -e "$root/$input" ] || [ -L "$root/$input" ];then
   [ -f "$root/$input" ] && [ -r "$root/$input" ] || return 2
   printf '%s\t' "$input"
   shasum -a 256 < "$root/$input" || return 2
  fi
 done
}
status=0;native_version=
if ! observe > "$w/before";then
 status=2;reason='a local or shared preset source is unavailable'
elif [ ! -s "$w/before" ];then
 verdict=not-applicable;reason='no local or shared CMake preset file'
else
 if [ -z "$engine" ];then
  engine=$(command -v shipyard-cmake || command -v cmake || :)
 fi
 if [ -z "$engine" ] || ! "$engine" --version > "$w/version" 2> "$w/error";then
  status=2;reason='the native CMake preset reader is unavailable'
 else
  native_version=$(sed -n '1s/^cmake version //p' "$w/version")
  if ! printf '%s\n' "$native_version" | grep -qxE '[0-9]+[.][0-9]+([.][0-9]+)?[-+.A-Za-z0-9]*';then
   native_version=;status=2;reason='the selected reader did not identify its CMake version'
  elif "$engine" -S "$root" --list-presets=all > "$w/list" 2> "$w/error";then
   verdict=pass;reason='CMake accepted the preset namespaces without duplicate names'
  elif grep -Eq '^Duplicate preset(s)?([ :]|$)' "$w/error";then
   status=1;reason='CMake refused a duplicate preset name in one category'
  else
   status=2;reason='CMake could not completely read the preset declarations and includes'
  fi
 fi
 if ! observe > "$w/after" || ! cmp -s "$w/before" "$w/after";then
  status=2;reason='the local or shared preset sources changed during inspection'
 fi
fi
case "$status" in
 0)remedy=-;;
 1)verdict=fail;remedy='give the local preset a unique name within its category';;
 2)verdict=blocked;remedy='restore readable preset declarations and use the native CMake launcher';;
esac
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
[ -z "$native_version" ] || printf 'identity\tcmake-version\t%s\n' "$native_version" >> "$w/report"
printf 'result\tpreset-name-unique\t%s\tpreset-files\t%s\t%s\n' "$verdict" "$reason" "$remedy" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
