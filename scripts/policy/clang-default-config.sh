#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-clang-default-config-test.sh -- verify the actual default and opted-out link plans without invoking the linker.
set -eu
LC_ALL=C; export LC_ALL
unset CCC_OVERRIDE_OPTIONS
if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then
  echo 'usage: clang-default-config.sh CLANG22_PREFIX' >&2
  exit 2
fi
prefix=$(CDPATH='' cd "$1" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/clang-default-config.XXXXXX")
trap 'rm -rf "$w"' EXIT
: > "$w/probe-input.o"
probe() {
  "$compiler" "$@" -### --target=x86_64-apple-macos10.9 "$w/probe-input.o" -o "$w/probe" > "$w/plan" 2>&1
}
valid_plan() {
  awk -v profile="$1" '
    /^[[:space:]]+"/ {
      input=index($0,"/probe-input.o\"")
      system_pos=index($0," \"-lSystem\"")
      if(!input)next
      links++
      archive=match($0,/\/librecaulk[.]a"/)
      wrapper=match($0,/\/librecaulk-libsystem[.]a"/)
      if (profile=="default" && !(input < archive && archive < system_pos))bad=1
      if (profile=="without" && (!system_pos || archive || wrapper))bad=1
    }
    END {exit !(links==1 && !bad)}
  ' "$w/plan"
}
status=0
for tool in clang clang++; do
  compiler=$prefix/bin/$tool
  if [ ! -x "$compiler" ] || ! probe; then
    printf 'clang-default-config: could not read the default link plan from %s\n' "$compiler" >&2
    exit 2
  fi
  if ! valid_plan default; then
    printf 'clang-default-config: %s: librecaulk.a must follow the object and precede -lSystem\n' "$tool" >&2
    status=1
  fi
  if ! probe --no-default-config; then
    printf 'clang-default-config: could not read the opted-out link plan from %s\n' "$compiler" >&2
    exit 2
  fi
  if ! valid_plan without; then
    printf 'clang-default-config: %s: --no-default-config must omit the Recaulk inputs\n' "$tool" >&2
    status=1
  fi
done
exit "$status"
