#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-drydock-direct-core-test.sh -- check the reviewed binary, then read direct branches in the selected architecture.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'drydock-direct-core: %s\n' "$1" >&2;exit 2; }
fail() { printf 'drydock-direct-core: %s\n' "$1" >&2;exit 1; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
case "$#:${1:-}" in
  4:x86_64|4:arm64|4:all|5:x86_64|5:arm64|5:all) ;;
  *)blocked 'usage: drydock-direct-core.sh x86_64|arm64|all CLANG22_PREFIX PACKAGE SOURCE_TGZ [RETAINED_NATIVE_LOG]';;
esac
selection=$1;prefix=$2;package=$3;source=$4;retained=${5:-}
[ -f "$package" ] && [ ! -L "$package" ] && [ -f "$source" ] && [ ! -L "$source" ] ||
  blocked 'select physical release package and source archive files'
package_hash=$(digest "$package") || blocked 'cannot hash the release package'
[ "$package_hash" = dc18a851e0396a1cc7418bbbf2f6bf9c9133d0fc589ec7e2a596e7690146caec ] ||
  blocked 'package differs from the reviewed Drydock v0.10.0 release'
source_hash=$(digest "$source") || blocked 'cannot hash the release source archive'
[ "$source_hash" = fa31f95cf2ff13d9cb5d6763f5aff3c1c2d34b390957c5d3985714340bf6f908 ] ||
  blocked 'source archive differs from the reviewed Drydock v0.10.0 source'
prefix=$(CDPATH='' cd "$prefix" && pwd -P) || blocked 'cannot locate the trusted LLVM tool prefix'
for tool in llvm-lipo llvm-nm llvm-objdump;do
  [ -x "$prefix/bin/$tool" ] || blocked "the trusted LLVM tool prefix lacks $tool"
done
w=$(mktemp -d "${TMPDIR:-/tmp}/drydock-direct-core.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/../pkg_read.sh" volume "$package" "$w/volume" || blocked 'cannot read the reviewed installed namespace'
program=$w/volume/usr/local/mavergreen/drydock/bin/drydock-macho-rewrite
[ -f "$program" ] && [ ! -L "$program" ] && [ -x "$program" ] || blocked 'cannot select the packaged rewrite executable'
program_hash=$(digest "$program") || blocked 'cannot hash the selected rewrite executable'
[ "$program_hash" = 9a57de8d1bec9f559d50360c98b4e8f48d33772f79192cb7f000031eba438e83 ] ||
  blocked 'selected executable differs from the reviewed Drydock rewrite command'
for arch in x86_64 arm64;do
  "$prefix/bin/llvm-lipo" -thin "$arch" "$program" -output "$w/$arch" ||
    blocked "cannot select the $arch Mach-O slice"
  "$prefix/bin/llvm-nm" "$w/$arch" > "$w/$arch.symbols" ||
    blocked "cannot read the $arch Mach-O definitions"
  if ! awk '
    $2~/^[Tt]$/ && $3~ /^_(main|ms_parse|me_run|me_statements|me_apply|mr_apply_image|mr_unmatched_verdict)$/ {symbols[$3]++}
    NF>=2 && $(NF-1)=="U" && $NF~/^_(exec[a-z]*|fork|vfork|popen|system|posix_spawnp?)$/ {bad=1}
    END {for (s in symbols) {n++;if(symbols[s]!=1)bad=1};exit (bad || n!=7)}
  ' "$w/$arch.symbols";then
    fail "the $arch program lacks a unique linked definition or imports a process-launch helper"
  fi
done
case "$selection" in all)set -- x86_64 arm64;;*)set -- "$selection";;esac
: > "$w/calls"
for arch in "$@";do
  (cd "$w" && "$prefix/bin/llvm-objdump" --disassemble-symbols=_main,_me_run,_me_statements,_me_apply \
    --no-show-raw-insn --disassemble-zeroes --symbolize-operands "$arch") > "$w/$arch.calls" ||
    blocked "the trusted disassembler cannot read $arch call instructions"
  awk -v arch="$arch" -f "$SELF/drydock-direct-core.awk" "$w/$arch.calls" ||
    fail "the $arch direct call chain does not reach the linked rewrite core"
  call_hash=$(digest "$w/$arch.calls") || exit 2
  printf 'identity\t%s-disassembly-sha256\t%s\n' "$arch" "$call_hash" >> "$w/calls"
done
native_sha=-
if [ -n "$retained" ];then
  [ -f "$retained" ] && [ ! -L "$retained" ] || blocked 'select the physical retained native transcript'
  cp "$retained" "$w/native.log" || blocked 'cannot retain the native transcript'
  native_sha=$(digest "$w/native.log") || exit 2
  [ "$native_sha" = 661faf7668d4bdde0e8811ea4f61cab1aca11b75ed0914033c22956d46f27926 ] ||
    blocked 'native transcript differs from the reviewed Mavericks run'
  awk '
    /^PASS alone: / {if(seen[$0]++)bad=1;alone++}
    /^(FAIL|SKIP) / {bad=1}
    /^cli_test: 0 failure\(s\)$/ {complete++}
    END {exit (bad || alone!=7 || complete!=1)}
  ' "$w/native.log" || blocked 'the native transcript lacks the seven complete isolated rewrite assertions'
  cmp -s "$retained" "$w/native.log" || blocked 'the native transcript changed during review'
fi
[ "$(digest "$package")" = "$package_hash" ] && [ "$(digest "$source")" = "$source_hash" ] ||
  blocked 'a bound release input changed during review'
{
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tdrydock-v0.10.0-direct-rewrite-core\nidentity\texecution-authority\tnone\n'
  printf 'identity\tsource-revision\t2c6a30b9aca354e8caf45cc9da8e4df8289dcf8d\n'
  printf 'identity\tsource-archive-sha256\t%s\nidentity\tpackage-sha256\t%s\nidentity\trewrite-executable-sha256\t%s\n' "$source_hash" "$package_hash" "$program_hash"
  printf 'identity\tlinked-definitions-observed\tx86_64,arm64\nidentity\tnative-transcript-sha256\t%s\n' "$native_sha"
  cat "$w/calls"
  printf 'result\tcontract-wording\tpass\t%s\treleased rewrite code calls the linked core directly\t-\n' "$selection"
} > "$w/report"
awk 'END {printf "end\t%d\n", NR-1}' "$w/report" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
