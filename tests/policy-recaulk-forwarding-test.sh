#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/backfill-forwarding.md -- check archive member identity, visibility and actual relocation references as separate observations.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/recaulk-forwarding-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
printf '%s\n' _one _two > "$w/inventory"
printf '%s\n' '_two image-local fixture' > "$w/private"
printf '%s\n' one-impl.o two-impl.o fwd-1.o fwd-2.o fwd-resolve.o > "$w/members"
cat > "$w/symbols" <<'DATA'
one-impl.o:
0000000000000000 (__TEXT,__text) external ___recaulk_impl_one
two-impl.o:
0000000000000000 (__TEXT,__text) private external ___recaulk_impl_two
fwd-1.o:
                 (undefined) external ___recaulk_impl_one
                 (undefined) external ___recaulk_resolve
00000000000001c0 (__DATA,__data) private external ___recaulk_slot_one
0000000000000000 (__TEXT,__text) external _one
fwd-2.o:
                 (undefined) external ___recaulk_impl_two
                 (undefined) external ___recaulk_resolve
00000000000001c0 (__DATA,__data) private external ___recaulk_slot_two
0000000000000000 (__TEXT,__text) private external _two
fwd-resolve.o:
0000000000000000 (__TEXT,__text) private external ___recaulk_resolve
DATA
cat > "$w/relocations" <<'DATA'
archive.a(fwd-1.o):
Relocation information (__TEXT,__text) 7 entries
address  pcrel length extern type    scattered symbolnum/value
000001ae True  long   True   SIGNED  False     ___recaulk_slot_one
000000ec True  long   True   BRANCH  False     ___recaulk_resolve
000000e7 True  long   True   SIGNED  False     ___recaulk_slot_one
000000e0 True  long   True   SIGNED  False     ___recaulk_impl_one
000000d9 True  long   False  SIGNED  False     2 (__TEXT,__cstring)
0000000c True  long   True   SIGNED  False     ___recaulk_slot_one
00000003 True  long   True   SIGNED1 False     ___recaulk_slot_one
archive.a(fwd-2.o):
Relocation information (__TEXT,__text) 7 entries
address  pcrel length extern type    scattered symbolnum/value
000001ae True  long   True   SIGNED  False     ___recaulk_slot_two
000000ec True  long   True   BRANCH  False     ___recaulk_resolve
000000e7 True  long   True   SIGNED  False     ___recaulk_slot_two
000000e0 True  long   True   SIGNED  False     ___recaulk_impl_two
000000d9 True  long   False  SIGNED  False     2 (__TEXT,__cstring)
0000000c True  long   True   SIGNED  False     ___recaulk_slot_two
00000003 True  long   True   SIGNED1 False     ___recaulk_slot_two
archive.a(fwd-resolve.o):
Relocation information (__TEXT,__text) 3 entries
address  pcrel length extern type    scattered symbolnum/value
00000072 True  long   True   BRANCH  False     _dlerror
0000005a True  long   True   BRANCH  False     _dlsym
00000025 True  long   True   BRANCH  False     _NSVersionOfRunTimeLibrary
DATA
measure() { awk -v archive=archive.a -f "$policy/recaulk-forwarding.awk" "$w/inventory" "$w/private" "$@"; }
[ "$(measure "$w/members" "$w/symbols" "$w/relocations")" = '1 1' ]
reject() {
 want=$1;shift
 rc=0
 measure "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 1 ] && grep -Fq "$want" "$w/error" || { cat "$w/error";printf 'FAIL: invalid archive facts returned %s\n' "$rc";exit 1; }
}
sed 's/private external _two/external _two/' "$w/symbols" > "$w/public"
reject 'fwd-2.o _two' "$w/members" "$w/public" "$w/relocations"
sed '/SIGNED  False     ___recaulk_impl_two/d' "$w/relocations" > "$w/no-fallback"
reject 'fwd-2.o _two' "$w/members" "$w/symbols" "$w/no-fallback"
sed '/BRANCH  False     _dlsym/d' "$w/relocations" > "$w/no-lookup"
reject 'incomplete forwarding resolver' "$w/members" "$w/symbols" "$w/no-lookup"
sed 's/fwd-2.o/fwd-3.o/' "$w/members" > "$w/other-member"
reject 'unexpected forwarding member fwd-3.o' "$w/other-member" "$w/symbols" "$w/relocations"
cat "$w/members" > "$w/duplicate"
printf '%s\n' fwd-2.o >> "$w/duplicate"
reject 'duplicate forwarding member fwd-2.o' "$w/duplicate" "$w/symbols" "$w/relocations"
mkdir -p "$w/tools/bin"
for tool in llvm-ar llvm-nm llvm-objdump; do
 printf '#!/bin/sh\nexit 99\n' > "$w/tools/bin/$tool";chmod +x "$w/tools/bin/$tool"
done
printf 'uncatalogued archive bytes\n' > "$w/archive.a"
rc=0
sh "$policy/recaulk-forwarding.sh" "$w/tools" "$w/archive.a" "$w/inventory" "$w/private" > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && grep -Fq 'librecaulk.a does not match the reviewed release input' "$w/error"
printf 'PASS: policy-recaulk-forwarding\n'
