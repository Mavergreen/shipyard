#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-clang-explicit-target-test.sh -- compile and link only a generated probe, then read its requested Mach-O target.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
LC_ALL=C;export LC_ALL
. "$SELF/../sdk-pins.sh"
[ "$#" = 1 ] && [ -d "$1" ] || {
 printf '%s\n' 'usage: clang-explicit-target.sh CLANG_PREFIX' >&2;exit 2;
}
prefix=$(CDPATH='' cd "$1" && pwd -P)
bin=$prefix/bin
for tool in clang clang++ llvm-lipo llvm-otool;do
 [ -x "$bin/$tool" ] && [ ! -d "$bin/$tool" ] || {
  printf 'clang-explicit-target: cannot find bin/%s\n' "$tool" >&2;exit 2;
 }
done
w=$(mktemp -d "${TMPDIR:-/tmp}/clang-explicit-target.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/tmp"
printf '%s\n' 'int main(void) { return 0; }' > "$w/probe.c"
printf '%s\n' '#include <vector>' 'int main() { return std::vector<int>(1, 0).at(0); }' > "$w/probe.cpp"
printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\n' > "$w/receipt"
status=0
result() {
 verdict=$1;reason=$2;remedy='use a compiler whose explicit target selects the pinned SDK and floor'
 case "$verdict" in
  pass)remedy=-;;
  fail)[ "$status" = 2 ] || status=1;;
  blocked)status=2;;
 esac
 printf 'result\texplicit-target-complete\t%s\t%s\t%s\t%s\n' "$verdict" "$subject" "$reason" "$remedy" >> "$w/receipt"
}
version_without_patch() {
 case "$1" in *.*.0)printf '%s\n' "${1%.0}";;*)printf '%s\n' "$1";;esac
}
for compiler in clang clang++;do
 case "$compiler" in clang)program=$w/probe.c;;clang++)program=$w/probe.cpp;;esac
 for arch in x86_64 arm64;do
  subject=$compiler:$arch
  floor=$(shipyard_sdk_floor "$arch") || exit 2
  target=$arch-apple-macos$floor
  output=$w/$compiler-$arch
  if ! env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C TMPDIR="$w/tmp" \
    "$bin/$compiler" "--target=$target" "$program" -o "$output" </dev/null > "$w/compiler.log" 2>&1;then
   cat "$w/compiler.log" >&2
   result fail 'compile and link failed with only an explicit target'
   continue
  fi
  if [ ! -f "$output" ] || [ -L "$output" ];then
   result fail 'compile succeeded without a regular linked executable'
   continue
  fi
  reader_status=0
  LIPO=$bin/llvm-lipo OTOOL=$bin/llvm-otool sh "$SELF/../macho-slices.sh" --require-readable "$output" > "$w/slices" || reader_status=$?
  case "$reader_status" in
   0);;
   1)result fail 'linked output is not Mach-O';continue;;
   *)result blocked 'the linked Mach-O target could not be read';continue;;
  esac
  if [ "$(awk 'END{print NR}' "$w/slices")" != 1 ] ||
     ! read -r actual kind minos sdk rest < "$w/slices" ||
     [ "$actual" != "$arch" ] || [ "$kind" != EXECUTE ] || [ -n "$rest" ];then
   result fail 'linked output must be one executable slice of the requested architecture'
   continue
  fi
  minos=$(version_without_patch "$minos")
  sdk=$(version_without_patch "$sdk")
  if reason=$(shipyard_sdk_rule "$arch" "$kind" "$minos" "$sdk");then
   digest=$(shasum -a 256 < "$output") || exit 2
   printf 'identity\t%s-%s-output-sha256\t%s\n' "$compiler" "$arch" "${digest%% *}" >> "$w/receipt"
   result pass "explicit target produced a $arch executable with deployment floor $minos and SDK $sdk"
  else
   result fail "$reason"
  fi
 done
done
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/receipt")" >> "$w/receipt"
sh "$SELF/format.sh" validate "$w/receipt" || exit 2
cat "$w/receipt"
exit "$status"
