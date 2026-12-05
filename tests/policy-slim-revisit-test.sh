#!/bin/sh
# platform: host-agnostic -- replay supplied dyld observations without launching a program.
# spec: scripts/policy/slim-revisit.sh -- preserve physical path identity and measured target-set differences.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/slim-revisit-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
w=$(CDPATH='' cd "$w" && pwd -P)
headers=include/llvm/Config
mkdir -p "$w/intel/$headers" "$w/arm/$headers" "$w/installed/bin" "$w/installed/lib" "$w/installed/other"
printf 'LLVM_TARGET(X86)\n' > "$w/intel/$headers/Targets.def"
printf 'LLVM_TARGET(AArch64)\nLLVM_TARGET(X86)\n' > "$w/arm/$headers/Targets.def"
printf 'fixture library bytes\n' > "$w/installed/lib/libdemo.dylib"
cp "$w/installed/lib/libdemo.dylib" "$w/installed/other/libdemo.dylib"
printf 'dyld: loaded: %s/bin/../lib/libdemo.dylib\n' "$w/installed" > "$w/host"
printf 'dyld: loaded: %s/lib/libdemo.dylib\n' "$w/installed" > "$w/target"
review() {
  sh "$here/scripts/policy/slim-revisit.sh" "$w/intel" "$w/arm" "$w/installed" libdemo.dylib \
    "$w/host" "$w/target" > "$w/report" 2> "$w/error"
}
review || { cat "$w/error" >&2;exit 1; }
sh "$here/scripts/policy/format.sh" validate "$w/report"
identity() { awk -F '\t' -v id="$1" -v value="$2" '$1=="identity" && $2==id && $3==value{n++} END{exit n!=1}' "$w/report"; }
identity divergent-target-sets triggered
identity shared-host-target-path triggered

printf 'LLVM_TARGET(X86)\nLLVM_TARGET(AArch64)\n' > "$w/intel/$headers/Targets.def"
printf 'dyld: loaded: %s/other/libdemo.dylib\n' "$w/installed" > "$w/target"
review || { cat "$w/error" >&2;exit 1; }
identity divergent-target-sets not-observed
identity shared-host-target-path not-observed

printf 'dyld: loaded: %s/lib/libdemo.dylib\n' "$w/installed" >> "$w/target"
status=0;review || status=$?
[ "$status" = 2 ] && [ ! -s "$w/report" ] && grep -Fq 'cannot identify one managed target library path' "$w/error"

mkdir "$w/external"
cp "$w/installed/lib/libdemo.dylib" "$w/external/libdemo.dylib"
ln -s "$w/external" "$w/installed/escape"
printf 'dyld: loaded: %s/escape/libdemo.dylib\n' "$w/installed" > "$w/target"
status=0;review || status=$?
[ "$status" = 2 ] && [ ! -s "$w/report" ] && grep -Fq 'cannot identify one managed target library path' "$w/error"
printf 'PASS: policy-slim-revisit\n'
