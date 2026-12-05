#!/bin/sh
# platform: host-agnostic
#   usage: toolchain-bin-merge.sh CLANG22_PREFIX X86_BIN ARM_BIN CANDIDATE_BIN
#          Verify an existing Clang bin candidate against the published .37 native and cross package trees.
# spec: tests/policy-lipo-slice-verification-test.sh -- the policy observation reuses the readonly exact-slice checker for pinned published inputs.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'toolchain-bin-merge: %s\n' "$1" >&2;exit 2; }
[ "$#" = 4 ] || blocked 'use CLANG22_PREFIX X86_BIN ARM_BIN CANDIDATE_BIN'
prefix=$(CDPATH='' cd "$1" && pwd -P) || blocked 'cannot select the trusted LLVM reader'
LIPO=$prefix/bin/llvm-lipo
[ -x "$LIPO" ] || blocked 'the trusted LLVM prefix lacks llvm-lipo'
export LIPO
shift
tmpdir=$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P) || blocked 'cannot resolve a scratch directory'
for input in "$@";do
 [ -d "$input" ] && [ ! -L "$input" ] || blocked 'select three physical bin trees'
 root=$(CDPATH='' cd "$input" && pwd -P) || blocked 'cannot resolve the selected tree'
 case "$tmpdir/" in "${root%/}/"*)blocked 'scratch directory overlaps a measured tree';;esac
done
w=$(mktemp -d "$tmpdir/toolchain-bin-merge.XXXXXX")
trap 'rm -rf "$w"' EXIT
digest() { sum=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${sum%% *}"; }
measure() {
 (cd "$1" && find . -type d -print) > "$w/$2.dirs.raw" || blocked "cannot enumerate the $2 bin directories"
 sort "$w/$2.dirs.raw" > "$w/$2.dirs" || blocked "cannot order the $2 bin directories"
 sh "$SELF/snapshot.sh" --tree --root "$1" --out "$w/$2.tsv" || blocked "cannot read the $2 bin tree"
 digest "$w/$2.tsv" || blocked "cannot measure the $2 bin tree"
}
printf '.\n' > "$w/flat"
x86=$(measure "$1" x86) || exit 2
cmp -s "$w/x86.dirs" "$w/flat" || blocked 'x86 bin does not have the published flat directory layout'
[ "$x86" = 7ce951ca8ed97efebc26e495625a33e6e0faf63ba4ac1b7c655629c6f04532f7 ] ||
 blocked 'x86 bin does not match the published .37 native package'
arm=$(measure "$2" arm) || exit 2
cmp -s "$w/arm.dirs" "$w/flat" || blocked 'arm bin does not have the published flat directory layout'
[ "$arm" = b18adac472370137cdb0893fec64868f9017bed59813b1a0441a65d5edcaf709 ] ||
 blocked 'arm bin does not match the published .37 cross package'
candidate=$(measure "$3" candidate) || exit 2
status=0
sh "$SELF/../lipo-merge-tree.sh" --a "$1" --b "$2" --verify "$3" --require-archs 'x86_64 arm64' || status=$?
if [ "$status" = 0 ];then
 for role in x86 arm candidate;do
  awk -F '\t' '$1=="subject" {print $2 "\t" $3 "\t" $4}' "$w/$role.tsv" > "$w/$role.modes" ||
   blocked "cannot read the $role bin entry modes"
 done
 if ! cmp -s "$w/x86.modes" "$w/candidate.modes" || ! cmp -s "$w/arm.modes" "$w/candidate.modes";then
  printf 'toolchain-bin-merge: candidate entry modes differ from the published bin trees\n' >&2
  status=1
 fi
fi
case "$status" in
 0)verdict=pass;reason='candidate preserves published paths links modes data and both exact Mach-O slices';fix=-;;
 1)verdict=fail;reason='candidate differs from the published paired bin trees';fix='review the named path mode or slice differences';;
 *)blocked 'cannot complete the candidate slice readback';;
esac
[ "$(measure "$1" x86-after)" = "$x86" ] && [ "$(measure "$2" arm-after)" = "$arm" ] &&
 [ "$(measure "$3" candidate-after)" = "$candidate" ] &&
 cmp -s "$w/x86.dirs" "$w/x86-after.dirs" && cmp -s "$w/arm.dirs" "$w/arm-after.dirs" &&
 cmp -s "$w/candidate.dirs" "$w/candidate-after.dirs" || blocked 'the measured bin trees changed during readback'
candidate_dirs=$(digest "$w/candidate.dirs") || blocked 'cannot measure the candidate directory layout'
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tclang22-22.1.8-mavericks.37-published-bin-merge\nidentity\texecution-authority\tnone\n'
 printf 'identity\tx86-package-sha256\t04af8f9b848c0565ddb76e916fff53ee8ff76f2ea26febc4eeba10bb36a7f66f\n'
 printf 'identity\tarm-package-sha256\t9989a2abb9209fcfd7c3f847ed19fc761da91757d87bf418a4697783ae04adec\n'
 printf 'identity\tx86-bin-sha256\t%s\nidentity\tarm-bin-sha256\t%s\nidentity\tcandidate-bin-sha256\t%s\n' "$x86" "$arm" "$candidate"
 printf 'identity\tcandidate-directories-sha256\t%s\n' "$candidate_dirs"
 printf 'result\tmerge-equivalence\t%s\tclang22-bin\t%s\t%s\nend\t9\n' "$verdict" "$reason" "$fix"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
