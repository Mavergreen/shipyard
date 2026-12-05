#!/bin/sh
# platform: host-agnostic -- only an actual native Mavericks host can perform the compile-and-run observation.
# spec: tests/policy-native-toolchain-default-test.sh -- read the selected product identity and test its default linked Mach-O before executing the probe.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
PATH=/usr/bin:/bin:/usr/sbin:/sbin; LC_ALL=C; export PATH LC_ALL
blocked() { printf 'native-toolchain-default: %s\n' "$1" >&2; exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2; printf '%s\n' "${hash%% *}"; }
[ "$#" = 2 ] || blocked 'usage: native-toolchain-default.sh INSTALLED_PRODUCT_PREFIX NEW_REPORT'
os=$(uname -s) && kernel=$(uname -r) && process=$(uname -m) || blocked 'cannot identify the execution host'
case "$os" in Darwin);;*) blocked 'requires a native Mavericks host';;esac
# platform: guarded macOS-only call -- the native target can be measured only on an actual Darwin host.
version=$(/usr/bin/sw_vers -productVersion) || blocked 'cannot identify the Darwin version'
architecture=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$scripts/lib/host-arch.sh"; mavergreen_host_arch) ||
  blocked 'cannot identify the hardware architecture'
sh "$here/mavericks-runtime-host.sh" "$os" "$version" "$kernel" "$process" "$architecture" ||
  blocked 'requires a native Mavericks host'

prefix=$(CDPATH='' cd "$1" && pwd -P) || blocked 'cannot resolve the installed product prefix'
manifest=$prefix/mavergreen.plist
[ -f "$manifest" ] && [ ! -L "$manifest" ] || blocked 'select a regular installed product manifest'
parent=$(CDPATH='' cd "$(dirname "$2")" && pwd -P) || blocked 'cannot resolve the report directory'
case "$parent/" in "$prefix/"*) blocked 'the report must stay outside the installed product';;esac
out=$parent/$(basename "$2")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
w=$(mktemp -d "$parent/.native-toolchain-default.XXXXXX")
pending=
trap 'rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"' EXIT
mkdir "$w/tmp" "$w/go-cache" "$w/go-path"

reader=$(sh "$scripts/fetch_stevedore.sh") || blocked 'cannot locate the pinned plist reader'
cp "$manifest" "$w/manifest" || blocked 'cannot retain the installed manifest'
product=$("$reader" plist get "$w/manifest" product) &&
  identifier=$("$reader" plist get "$w/manifest" identifier) &&
  release=$("$reader" plist get "$w/manifest" version) || blocked 'cannot read the installed product identity'
case "$release" in ''|*[!A-Za-z0-9._+-]*) blocked 'invalid installed product version';;esac
case "$product" in
  clang22) set -- clang clang++; reader_bin=$prefix/bin;;
  go126|go127) set -- go; reader_bin=$prefix/../clang22/bin;;
  rust) set -- rustc; reader_bin=$prefix/../clang22/bin;;
  swift-toolchain) set -- swiftc; reader_bin=$prefix/../clang22/bin;;
  *) blocked 'the installed product has no supported native default-target probe';;
esac
[ "$(sh "$scripts/product-name.sh" identifier "$product")" = "$identifier" ] || blocked 'installed identifier differs from the registered product'
[ -d "$prefix/bin" ] && [ ! -L "$prefix/bin" ] || blocked 'select an installed physical bin directory'
[ -x "$reader_bin/llvm-lipo" ] && [ -x "$reader_bin/llvm-otool" ] || blocked 'cannot locate the installed Clang Mach-O readers'
sdk_cache=${MAVERICKS_SDK_CACHE:-${HOME:-}/Library/Caches/mavericks-sdk}
if [ "$product" = swift-toolchain ]; then
  [ -f "$sdk_cache/MacOSX10.9.sdk/SDKSettings.plist" ] || blocked 'Swift needs its retained pinned Mavericks SDK cache'
  sdk_cache=$(CDPATH='' cd "$sdk_cache" && pwd -P) || blocked 'cannot resolve the Swift SDK cache'
fi

marker='Shipyard native target'
printf '#include <stdio.h>\nint main(void) { return puts("%s") < 0; }\n' "$marker" > "$w/probe.c"
printf '#include <cstdio>\n#include <vector>\nint main() { return std::vector<int>(1,42).at(0)!=42 || std::puts("%s")<0; }\n' "$marker" > "$w/probe.cpp"
printf 'package main\n/* static int answer(void) { return 42; } */\nimport "C"\nfunc main() { if C.answer() != 42 { panic("cgo failed") }; println("%s") }\n' "$marker" > "$w/probe.go"
printf 'fn main() { println!("%s"); }\n' "$marker" > "$w/probe.rs"
printf 'print("%s")\n' "$marker" > "$w/probe.swift"
printf '%s\n' "$marker" > "$w/expected"

driver_identity() (
  driver=$prefix/bin/$1; hops=0
  newline='
'
  while [ -L "$driver" ]; do
    target=$(readlink "$driver" && printf '.') || exit 2
    target=${target%"$newline."}
    case "$target" in ''|.|..|*[!A-Za-z0-9._+-]*) exit 2;; esac
    driver=$prefix/bin/$target
    hops=$((hops + 1)); [ "$hops" -le 40 ] || exit 2
  done
  [ -f "$driver" ] && [ -x "$driver" ] && digest "$driver"
)
record_failure() {
  printf 'result\ttarget-default\tfail\t%s\t%s\tcheck the installed compiler default\n' "$tool" "$1" >> "$w/report"
  printf 'native-toolchain-default: %s: %s\n' "$tool" "$1" >&2
  status=1
}
manifest_sha=$(digest "$w/manifest") || blocked 'cannot digest the installed manifest'
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\n'
  printf 'identity\tinstalled-manifest-sha256\t%s\nidentity\tproduct\t%s\nidentity\tproduct-version\t%s\n' "$manifest_sha" "$product" "$release"
  printf 'identity\truntime-os-version\t%s\nidentity\truntime-hardware-arch\t%s\nidentity\truntime-kernel\t%s\n' "$version" "$architecture" "$kernel"
} > "$w/report"
status=0
cd "$w"
for tool in "$@"; do
  driver_sha=$(driver_identity "$tool") || blocked "cannot identify bin/$tool inside the selected product"
  printf 'identity\tdriver-%s-sha256\t%s\n' "$tool" "$driver_sha" >> "$w/report"
  output=$w/test-$tool
  case "$tool" in
    clang) set -- -o "$output" probe.c;; clang++) set -- -o "$output" probe.cpp;; go) set -- build -o "$output" probe.go;;
    rustc) set -- -o "$output" probe.rs;; swiftc) set -- -module-cache-path "$w/module-cache" -o "$output" probe.swift;;
  esac
  compile_status=0
  env -i PATH="$PATH" LC_ALL=C TMPDIR="$w/tmp" GOENV=off GOCACHE="$w/go-cache" GOPATH="$w/go-path" GOPROXY=off GOSUMDB=off \
    MAVERICKS_SDK_CACHE="$sdk_cache" "$prefix/bin/$tool" "$@" </dev/null > "$w/compiler.log" 2>&1 || compile_status=$?
  [ "$(driver_identity "$tool")" = "$driver_sha" ] || blocked "bin/$tool changed during compilation"
  if [ "$compile_status" != 0 ] || [ ! -f "$output" ] || [ -L "$output" ] || [ ! -x "$output" ]; then
    cat "$w/compiler.log" >&2
    record_failure 'default compile and link did not produce an executable'
    continue
  fi
  read_status=0
  LIPO="$reader_bin/llvm-lipo" OTOOL="$reader_bin/llvm-otool" sh "$scripts/macho-slices.sh" --require-readable "$output" > "$w/slices" || read_status=$?
  case "$read_status" in 0|1);;*) blocked "cannot read the output from $tool";;esac
  if ! awk 'NF==4 && $1=="x86_64" && $2=="EXECUTE" && $3~/^10[.]9([.]0)*$/ && $4~/^10[.]9([.]0)*$/ {valid++} END{exit !(NR==1 && valid==1)}' "$w/slices"; then
    record_failure 'default output must be one x86_64 executable with deployment 10.9 and SDK 10.9'
    continue
  fi
  output_sha=$(digest "$output") || blocked "cannot digest the output from $tool"
  printf 'identity\toutput-%s-sha256\t%s\n' "$tool" "$output_sha" >> "$w/report"
  run_status=0
  env -i PATH="$PATH" LC_ALL=C TMPDIR="$w/tmp" "$output" </dev/null > "$w/run.log" 2>&1 || run_status=$?
  [ "$(digest "$output")" = "$output_sha" ] || blocked "the output from $tool changed during execution"
  if [ "$run_status" = 0 ] && cmp -s "$w/expected" "$w/run.log"; then
    printf 'result\ttarget-default\tpass\t%s\tx86_64 10.9 SDK 10.9 probe executed\t-\n' "$tool" >> "$w/report"
  else
    record_failure 'default executable did not complete its native probe'
  fi
done
cmp -s "$manifest" "$w/manifest" || blocked 'the installed manifest changed during measurement'
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX") || exit 2
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the new receipt'
exit "$status"
