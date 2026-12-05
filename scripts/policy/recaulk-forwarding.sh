#!/bin/sh
# platform: host-agnostic
#   usage: recaulk-forwarding.sh CLANG22_PREFIX ARCHIVE GENERATED_LIST IMAGE_LOCAL_DECLARATION
#          Verifies Recaulk 20261201.1's pinned archive and generated forwarding records.
# spec: tests/policy-recaulk-forwarding-test.sh -- read the exact captured archive, inventory and source declaration through LLVM.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'recaulk-forwarding: %s\n' "$1" >&2;exit 2; }
[ "$#" = 4 ] || blocked 'use CLANG22_PREFIX ARCHIVE GENERATED_LIST IMAGE_LOCAL_DECLARATION'
prefix=$(CDPATH='' cd "$1" && pwd -P) || blocked 'cannot find the pinned LLVM readers'
for reader in llvm-ar llvm-nm llvm-objdump;do
 [ -x "$prefix/bin/$reader" ] || blocked "missing $reader from the pinned LLVM prefix"
done
w=$(mktemp -d "${TMPDIR:-/tmp}/recaulk-forwarding.XXXXXX")
trap 'rm -rf "$w"' EXIT
checked_copy() {
 [ -f "$1" ] && [ ! -L "$1" ] && cp "$1" "$w/$2" || blocked "cannot copy $2"
 sum=$(shasum -a 256 < "$w/$2") || blocked "cannot read $2"
 [ "${sum%% *}" = "$3" ] || blocked "$2 does not match the reviewed release input"
}
checked_copy "$2" librecaulk.a e1f4c69492b0ed4868a9f1a846dad27c67a92a59da6a3415e50c78d435e663d5
checked_copy "$3" forward-list 9fdedc2200f0f24a13778234e41db641d168365e82fa3dab71f7f74bd3687bb4
checked_copy "$4" image-local ab1ff683a14cc57321b87e9400d3ec77a894aa70e9c2af88ac67304a833f79bb
archive=$w/librecaulk.a
"$prefix/bin/llvm-ar" t "$archive" > "$w/members" &&
 "$prefix/bin/llvm-nm" -m "$archive" > "$w/symbols" &&
 "$prefix/bin/llvm-objdump" --macho --reloc "$archive" > "$w/relocations" ||
 blocked 'the pinned readers could not read the released archive'
awk -v archive="$archive" -f "$SELF/recaulk-forwarding.awk" "$w/forward-list" "$w/image-local" \
 "$w/members" "$w/symbols" "$w/relocations" > "$w/counts" || exit 1
read -r public private < "$w/counts" || exit 2
[ "$public:$private" = 145:2 ] || blocked 'the measured scope differs from the known release forwarding set'
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\trecaulk-static-forwarding-20261201-1\nidentity\texecution-authority\tnone\n'
 printf 'identity\tsource-commit\t1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb\n'
 for input in librecaulk.a forward-list image-local;do
  sum=$(shasum -a 256 < "$w/$input") || exit 2
  printf 'identity\t%s-sha256\t%s\n' "$input" "${sum%% *}"
 done
 printf 'result\tbackfill-forwarding\tpass\trecaulk\t%s public and %s private trampolines bind their fallback and shared resolver\t-\n' "$public" "$private"
 printf 'end\t7\n'
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
