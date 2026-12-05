#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-clang-default-config-test.sh -- verify link ordering and the effective target of the actual compiler drivers.
set -eu
LC_ALL=C; export LC_ALL
unset CCC_OVERRIDE_OPTIONS
if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then
  echo 'usage: clang-default-config.sh CLANG22_PREFIX' >&2
  exit 2
fi
prefix=$(CDPATH='' cd "$1" && pwd -P)
scripts=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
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
[ "$status" = 0 ] || exit "$status"

mkdir "$w/home"
printf 'int shipyard_default_target(void) { return 0; }\n' > "$w/target-source.c"
target_driver() {
  env -i PATH="$PATH" HOME="$w/home" TMPDIR="$w" LC_ALL=C "$compiler" "$@"
}
target_triple() {
  target_driver "$@" -### -x "$language" -c "$w/target-source.c" > "$w/target-plan" 2>&1 || return 2
  awk '
    /^ +"/ && /"-cc1"/ {
      for(i=1;i<NF;i++)if($i=="\"-triple\"") {n++;triple=$(i+1);gsub(/"/,"",triple)}
    }
    END {if(n!=1 || !length(triple))exit 2;print triple}
  ' "$w/target-plan"
}
target_object() {
  target_driver "$@" -x "$language" -c "$w/target-source.c" -o "$w/target.o" > "$w/target-build" 2>&1 || return 2
  LIPO="$prefix/bin/llvm-lipo" OTOOL="$prefix/bin/llvm-otool" \
    sh "$scripts/macho-slices.sh" --require-readable "$w/target.o" > "$w/target-slices" || return 2
  awk 'NF==4 && $1=="x86_64" && $2=="OBJECT" && $3~/^10[.]9([.]0)*$/ {n++} END{exit !(NR==1 && n==1)}' "$w/target-slices"
}
for tool in clang clang++;do
  compiler=$prefix/bin/$tool
  case "$tool" in clang) language=c;; clang++) language=c++;; esac
  configured=$(target_triple) && builtin=$(target_triple --no-default-config) || {
    printf 'clang-default-config: could not measure the default target of %s\n' "$compiler" >&2;exit 2;
  }
  if [ "$configured" != x86_64-apple-macosx10.9.0 ] || [ "$builtin" != "$configured" ];then
    printf 'clang-default-config: %s: default target %s with configuration and default target %s with --no-default-config; expected x86_64 macOS 10.9 in both cases\n' "$tool" "$configured" "$builtin" >&2
    exit 1
  fi
  for profile in configured builtin;do
    case "$profile" in configured) set --;; builtin) set -- --no-default-config;; esac
    target_status=0
    target_object "$@" || target_status=$?
    case "$target_status" in
      0);;
      1) printf 'clang-default-config: %s: %s object is not x86_64 macOS 10.9\n' "$tool" "$profile" >&2;exit 1;;
      *) cat "$w/target-build" >&2
         printf 'clang-default-config: could not build or read the %s object from %s\n' "$profile" "$compiler" >&2;exit 2;;
    esac
  done
done
