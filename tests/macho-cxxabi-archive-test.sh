#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MC="$here/../scripts/macho-cxxabi.sh"
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22" 2>/dev/null)" || { echo "SKIP: no clang22 to fetch"; exit 77; }
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/mc-archive.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
export LIPO="$CL/bin/llvm-lipo" OTOOL="$CL/bin/llvm-otool" NM="$CL/bin/llvm-nm"
AR="$CL/bin/llvm-ar"
cd "$w"

printf 'void __cxa_throw(void) {}\n' > throw.c
"$CL/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c throw.c -o throw.o
printf 'rustc 1.99.1 metadata, not an object\n' > lib.rmeta

"$AR" rcs t.rlib throw.o lib.rmeta
out="$(sh "$MC" t.rlib)" && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "archive with an rmeta member: exit $rc, want 0"
[ "$out" = "x86_64 defines ___cxa_throw visible" ] || fail "archive with an rmeta member: got '$out'"
echo "ok: archive with an rmeta member is read"

size="$(wc -c < throw.o | tr -d ' ')"
dd if=throw.o bs=1 count=$((size / 2)) of=corrupt.o 2>/dev/null
"$AR" rcS bad.a corrupt.o lib.rmeta
sh "$MC" bad.a > /dev/null 2>&1 && rc=0 || rc=$?
[ "$rc" -eq 4 ] || fail "corrupt Mach-O member: exit $rc, want 4"
echo "ok: corrupt Mach-O member still fails"

printf 'void __cxa_call_terminate(void) {}\n' > term.c
mkdir dup1 dup2
cp throw.o dup1/m.o
"$CL/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c term.c -o dup2/m.o
"$AR" rcS dup.a dup1/m.o dup2/m.o
out="$(sh "$MC" dup.a)" || fail "two members of one name: exit $?"
want="$(printf 'x86_64 defines ___cxa_call_terminate visible\nx86_64 defines ___cxa_throw visible')"
[ "$out" = "$want" ] || fail "two members of one name: got '$out'"
echo "ok: members sharing a name are all read"

printf '#!/bin/sh\ncase "$1" in *N*) echo "ar: illegal option -- N" >&2; exit 1 ;; esac\nexec "%s" "$@"\n' "$AR" > ar-no-n
chmod +x ar-no-n
out="$(AR="$w/ar-no-n" sh "$MC" dup.a)" || fail "two members of one name, ar without N: exit $?"
[ "$out" = "$want" ] || fail "two members of one name, ar without N: got '$out'"
echo "ok: members sharing a name are read by an ar without N"

"$CL/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -flto -c throw.c -o bc.o
"$AR" rcS bc.a bc.o lib.rmeta
sh "$MC" bc.a > /dev/null 2>"$w/bc.err" && rc=0 || rc=$?
[ "$rc" -eq 4 ] || fail "bitcode member: exit $rc, want 4"
grep -q 'bc.o' "$w/bc.err" || fail "bitcode member: stderr does not name the member"
echo "ok: bitcode member exits 4, named"

: > empty.txt
"$AR" rcS none.a lib.rmeta empty.txt
sh "$MC" none.a > /dev/null 2>&1 && rc=0 || rc=$?
[ "$rc" -eq 1 ] || fail "archive with no Mach-O member: exit $rc, want 1"
"$AR" rcS empty.a
sh "$MC" empty.a > /dev/null 2>&1 && rc=0 || rc=$?
[ "$rc" -eq 1 ] || fail "empty archive: exit $rc, want 1"
echo "ok: archive with no Mach-O member is not Mach-O"

"$CL/bin/clang" --no-default-config -target i386-apple-macos10.9 -c throw.c -o throw-i386.o
"$AR" rcS x86.a throw.o
"$AR" rcS i386.a throw-i386.o
"$LIPO" -create x86.a i386.a -output fat.a
out="$(sh "$MC" fat.a)" || fail "fat archive: exit $?"
want="$(printf 'x86_64 defines ___cxa_throw visible\ni386 defines ___cxa_throw visible')"
[ "$(printf '%s\n' "$out" | LC_ALL=C sort)" = "$(printf '%s\n' "$want" | LC_ALL=C sort)" ] || fail "fat archive: got '$out'"
echo "ok: every slice of a fat archive is read"

mkdir xnm
printf '#!/bin/sh\ncase "$1" in --version) exec "%s" --version ;; esac\nfor a; do [ "$a" = --no-llvm-bc ] && exec "%s" "$@"; done\necho "nm: error: Not an int attribute" >&2; exit 1\n' "$NM" "$NM" > xnm/nm
chmod +x xnm/nm
out="$(NM="$w/xnm/nm" sh "$MC" x86.a)" || fail "llvm-nm named nm: exit $?"
[ "$out" = "x86_64 defines ___cxa_throw visible" ] || fail "llvm-nm named nm: got '$out'"
echo "ok: an llvm-nm by any name skips embedded bitcode"

. "$here/lib/fat-fixtures.sh"
for st in 14 15 16 17; do thin32 12 "$st" "s$st.o"; "$AR" rcs "s$st.a" "s$st.o"; done
"$LIPO" -create s14.a s15.a s16.a s17.a -output fatarm.a
sh "$MC" fatarm.a > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "a fat archive of Cortex-M slices, subtypes 14 to 17: exit $rc, want 0: $(cat err)"
mkfat 32 fatarm.o s14.o s15.o s16.o s17.o; "$AR" rcs fatmember.a fatarm.o
sh "$MC" fatmember.a > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "an archive whose member is a fat Cortex-M object, subtypes 14 to 17: exit $rc, want 0: $(cat err)"
sh "$MC" fatarm.o > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "a fat Cortex-M object, subtypes 14 to 17: exit $rc, want 0: $(cat err)"
head -c 40 fatarm.o > trunc.o
sh "$MC" trunc.o > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 1 ] || fail "a truncated fat file lipo -info refuses is not Mach-O, as before: exit $rc, want 1: $(cat err)"
"$AR" rcS truncmember.a trunc.o
sh "$MC" truncmember.a > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 4 ] && grep -q truncated err || fail "an archive member with a truncated fat header: exit $rc, want 4 naming it: $(cat err)"
echo "ok: every fat slice is cut from its header, whatever lipo calls it"

# spec: scripts/macho-cxxabi.sh "fails closed" -- a LIPO that dies by a signal is a reader that died (exit 4), not a
#       file that is not Mach-O (exit 1); a LIPO that only refuses the file is still exit 1
printf '#!/bin/sh\necho "lipo: Stack dump:" >&2\nkill -SEGV $$\n' > lipo-segv; chmod +x lipo-segv
printf '#!/bin/sh\nexit 1\n' > lipo-no; chmod +x lipo-no
LIPO="$w/lipo-segv" sh "$MC" throw.o > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 4 ] && grep -q 'lipo-segv -info.*signal' err && grep -q 'Stack dump' err || fail "a LIPO killed by a signal: exit $rc, want 4 naming it: $(cat err)"
LIPO="$w/lipo-no" sh "$MC" throw.o > /dev/null 2> err && rc=0 || rc=$?
[ "$rc" -eq 1 ] || fail "a LIPO that refuses the file: exit $rc, want 1: $(cat err)"
echo "ok: a reader killed by a signal fails closed"
