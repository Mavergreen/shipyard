#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-toolchain-fat-driver-test.sh -- read the packaged clang driver, its actual host slices and both staged LLVM target declarations.
set -eu
LC_ALL=C;export LC_ALL
scripts=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$scripts/lib/mach-nm.sh"
. "$scripts/sdk-pins.sh"
fail() { printf 'toolchain-fat-driver: %s\n' "$*" >&2;exit 1; }
blocked() { printf 'toolchain-fat-driver: %s\n' "$*" >&2;exit 2; }
[ "$#" = 3 ] || blocked 'usage: toolchain-fat-driver.sh MERGED.pkg X86_64_STAGE ARM64_STAGE'
pkg=$1
[ -f "$pkg" ] && [ ! -L "$pkg" ] || blocked 'expected one physical merged package'
x86=$(CDPATH='' cd "$2" && pwd -P) || blocked 'cannot read the x86_64 build stage'
arm=$(CDPATH='' cd "$3" && pwd -P) || blocked 'cannot read the arm64 build stage'
[ "$x86" != "$arm" ] || blocked 'expected independent thin build stages'
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-fat-driver.XXXXXX")
trap 'rm -rf "$w"' EXIT
w=$(CDPATH='' cd "$w" && pwd -P)
driver=bin/clang-22
target_file=include/llvm/Config/Targets.def
physical_file() {
  [ -f "$1" ] && [ ! -L "$1" ] &&
    [ "$(CDPATH='' cd "${1%/*}" && pwd -P)" = "${1%/*}" ]
}
targets() {
  physical_file "$1" || return 1
  awk '
   /^LLVM_TARGET[[:space:]]*\(/ {
     if($0!~/^LLVM_TARGET\([A-Za-z][A-Za-z_0-9]*\)[[:space:]]*$/){bad=1;next}
     name=$0;sub(/^LLVM_TARGET\(/,"",name);sub(/\)[[:space:]]*$/,"",name)
     if(seen[name]++)bad=1
     print name;n++
   }
   END{exit bad || !n ? 1 : 0}
  ' "$1" > "$w/targets.raw" || return 1
  sort "$w/targets.raw"
}
fingerprint() { shasum -a 256 < "$1" > "$w/hash" && read -r digest rest < "$w/hash" && printf '%s\n' "$digest"; }
targets "$x86/$target_file" > "$w/x86.targets" || blocked 'cannot read a physical x86_64 build target declaration'
targets "$arm/$target_file" > "$w/arm.targets" || blocked 'cannot read a physical arm64 build target declaration'
cmp -s "$w/x86.targets" "$w/arm.targets" || fail 'host build target declarations differ'

pkg_digest=$(fingerprint "$pkg") || blocked 'cannot hash the candidate package'
sh "$scripts/pkg_read.sh" expand "$pkg" "$w/expanded" || blocked 'cannot expand the candidate package'
physical_file "$w/expanded/Distribution" || blocked 'cannot read a physical package distribution'
sh "$scripts/pkg_read.sh" facts "$w/expanded" > "$w/pkg.facts" || blocked 'cannot read package distribution facts'
if ! awk '
 $1=="distribution" && $2=="host-architectures" {
   if(NF==3 && ($3=="x86_64,arm64" || $3=="arm64,x86_64"))archs++
   else bad=1
 }
 $1=="distribution" && $2=="os-version-min" {if(NF==3 && $3=="10.9.5")minimum++;else bad=1}
 $1=="distribution" && $2=="os-version-max" {bad=1}
 END{exit bad || archs!=1 || minimum!=1 ? 1 : 0}
' "$w/pkg.facts";then
  fail 'distribution must admit x86_64 and arm64 at 10.9.5'
fi
sh "$scripts/pkg_read.sh" volume "$w/expanded" "$w/volume" || blocked 'cannot read the installed package namespace'
prefix=$w/volume/usr/local/mavergreen/clang22
image=$prefix/$driver
physical_file "$image" && [ -x "$image" ] || fail 'expected a physical executable at clang22/bin/clang-22'
[ -L "$prefix/bin/clang" ] && [ "$(readlink "$prefix/bin/clang")" = clang-22 ] || fail 'the installed clang entry point must select clang-22'
targets "$prefix/$target_file" > "$w/pkg.targets" || blocked 'cannot read a physical packaged build target declaration'
cmp -s "$w/x86.targets" "$w/pkg.targets" || fail 'packaged target declaration differs from its host builds'

LIPO=$(shipyard_mach_tool lipo) || blocked 'cannot select the Mach-O slice reader'
export LIPO
sh "$scripts/macho-slices.sh" --require-readable "$image" > "$w/slices" || blocked 'cannot read the packaged driver slices'
if ! awk 'NF!=4 || $2!="EXECUTE" {bad=1} {seen[$1]++}
 END{exit bad || NR!=2 || seen["x86_64"]!=1 || seen["arm64"]!=1 ? 1 : 0}' "$w/slices";then
  fail 'the packaged driver must be one executable with x86_64 and arm64 slices'
fi
while read -r arch type floor sdk;do
  reason=$(shipyard_sdk_rule "$arch" "$type" "$floor" "$sdk") || fail "$reason"
  case "$arch" in x86_64)stage=$x86;;arm64)stage=$arm;;esac
  physical_file "$stage/$driver" || blocked "cannot read a physical $arch build driver"
  "$LIPO" -thin "$arch" "$image" -output "$w/$arch" || blocked "cannot read back the packaged $arch driver slice"
  cmp -s "$w/$arch" "$stage/$driver" || fail "packaged $arch driver slice differs from its host build"
  digest=$(fingerprint "$w/$arch") || blocked "cannot hash the packaged $arch driver slice"
  printf 'host-slice\t%s\t%s\t%s\t%s\n' "$arch" "$floor" "$sdk" "$digest"
done < "$w/slices" > "$w/proof"
[ "$(fingerprint "$pkg")" = "$pkg_digest" ] || blocked 'candidate package changed while being read'
printf 'package-sha256\t%s\n' "$pkg_digest"
awk '{print "target\t" $0}' "$w/pkg.targets"
cat "$w/proof"
