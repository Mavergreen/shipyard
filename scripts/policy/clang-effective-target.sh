#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-clang-effective-target-test.sh -- read Clang code-generation targets without generating an object.
set -eu
LC_ALL=C;export LC_ALL
unset CCC_OVERRIDE_OPTIONS MACOSX_DEPLOYMENT_TARGET SDKROOT
if [ "$#" -ne 1 ] || [ ! -d "$1" ];then
 printf '%s\n' 'usage: clang-effective-target.sh CLANG22_PREFIX' >&2
 exit 2
fi
prefix=$(CDPATH='' cd "$1" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/clang-effective-target.XXXXXX")
trap 'rm -rf "$w"' EXIT
read_triple() {
 "$compiler" "$@" '-###' -c -x "$language" /dev/null -o /dev/null > "$w/plan" 2>&1 &&
 awk '
  /^[[:space:]]+"/ && $2=="\"-cc1\"" {
   for(i=2;i<NF;i++)if($i=="\"-triple\"" && $(i+1)~/^"[A-Za-z0-9_.-]+"$/) {
    triple=$(i+1);count++
   }
  }
  END{if(count!=1)exit 2;print substr(triple,2,length(triple)-2)}
 ' "$w/plan"
}
status=0
for tool in clang clang++;do
 compiler=$prefix/bin/$tool
 case "$tool" in clang)language=c;;clang++)language=c++;;esac
 if [ ! -x "$compiler" ] ||
    ! configured=$(read_triple) ||
    ! bare=$(read_triple --no-default-config);then
  printf 'clang-effective-target: cannot read both code-generation targets from %s\n' "$compiler" >&2
  exit 2
 fi
 printf '%s\t%s\t%s\n' "$tool" "$configured" "$bare"
 case "$configured:$bare" in
  x86_64-apple-macosx10.9:x86_64-apple-macosx10.9|x86_64-apple-macosx10.9.0:x86_64-apple-macosx10.9.0) ;;
  *)
   printf 'clang-effective-target: %s expected Mavericks x86_64 in both modes, got %s and %s\n' "$tool" "$configured" "$bare" >&2
   status=1;;
 esac
done
exit "$status"
