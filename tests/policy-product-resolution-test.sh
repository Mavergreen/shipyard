#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/product-resolution.sh -- exercise one selected Recaulk path, a duplicate, and unmeasured resolution.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/product-resolution.XXXXXX")
trap 'rm -rf "$w"' EXIT
w=$(CDPATH='' cd "$w" && pwd -P)
selected=$w/clang22
extra=$w/second\ copy
for copy in "$selected" "$extra"; do
  mkdir -p "$copy/bin" "$copy/include/recaulk" "$copy/lib"
  : > "$copy/include/recaulk/_recaulk_macports_string.h"
  : > "$copy/lib/librecaulk.a"
done
ln -s "$selected" "$w/alias"
checker=$here/scripts/policy/product-resolution.sh
check() {
  expected=$1
  message=$2
  rc=0
  sh "$checker" "$selected" "$w" "$w/trace" >"$w/result" 2>&1 || rc=$?
  if [ "$expected" -ne "$rc" ] || ! grep -Fq -- "$message" "$w/result"; then
    cat "$w/result" >&2
    printf 'FAIL: expected %s (%s), got %s\n' "$expected" "$message" "$rc" >&2
    exit 1
  fi
}
headers() {
  printf ' "/tool/clang" "-cc1" "-isystem" "%s" %s\n' "$1" "${2-}"
}
link() {
  printf ' "/tool/portable-ld" "%s" "-lSystem" %s\n' "$1" "${2-}"
}
{
  headers "$selected/bin/../include/recaulk" '"-I" "alias/include"'
  link "$w/alias/lib/librecaulk.a"
} > "$w/trace"
check 0 "selected Recaulk: $selected"

{
  headers "$selected/include/recaulk" "\"-idirafter\" \"$extra/include/recaulk\""
  link "$selected/lib/librecaulk.a"
} > "$w/trace"
check 1 "remove the second include or library path: $extra"

{
  headers "$selected/include/recaulk"
  link "$selected/lib/librecaulk.a" "\"-L$extra/lib\""
} > "$w/trace"
check 1 "remove the second include or library path: $extra"

cp "$extra/lib/librecaulk.a" "$extra/lib/librecaulk-libsystem.a"
ln -s "$extra/lib/librecaulk-libsystem.a" "$selected/lib/librecaulk-libsystem.a"
{
  headers "$selected/include/recaulk"
  link "$selected/lib/librecaulk-libsystem.a"
} > "$w/trace"
check 1 "remove the second include or library path: $extra"

headers "$extra/include/recaulk" > "$w/trace"
check 1 "expected selected Recaulk under $selected"

link "$selected/lib/librecaulk.a" '"@more.rsp"' > "$w/trace"
check 2 'unresolved response file'
link "$selected/lib/librecaulk.a" '"-lrecaulk"' > "$w/trace"
check 2 'unresolved Recaulk library name'
headers "$selected/include/recaulk" '"-ivfsoverlay" "/tmp/vfs.yaml"' > "$w/trace"
check 2 'unresolved virtual or indirect inputs'
headers "$selected/include/recaulk" '"-idirafter' > "$w/trace"
check 2 'invalid quoted driver arguments'
printf 'clang: error: no such file\n' > "$w/trace"
check 2 'driver reported an error'
link /tool/input.o > "$w/trace"
check 1 'no selected Recaulk input is visible'
printf 'PASS: policy-product-resolution\n'
