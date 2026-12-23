#!/bin/sh
# platform: host-agnostic
#   usage: [LIPO=<lipo>] [OTOOL=<otool>] macho-slices.sh FILE
#          Prints one line per distinct (arch, filetype, minos, sdk) in FILE: "<arch> <filetype> <minos> <sdk>",
#          "-" where a slice records no version load command (a kext), "?" for a missing field. <arch> is
#          the name Apple's lipo prints (armv7em, never llvm-lipo's thumbv7em), or "cputype:cpusubtype" for a
#          slice it has no name for; a fat file's slices are named and cut by its own header. A static
#          archive yields one line per distinct pair across its members. Exit 0 with lines; 1 if FILE is
#          not Mach-O; 2 on a usage error; 4 if a reader (LIPO or OTOOL) is missing or failed on a file
#          the other reader already read, which a caller must not mistake for 1.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the ONE parser
#       of recorded versions, shared by the compat guard and artifact-facts.sh.
set -eu
. "$(cd "$(dirname "$0")" && pwd)/lib/mach-nm.sh"
LIPO="$(shipyard_mach_tool lipo)"; OTOOL="$(shipyard_mach_tool otool)"
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "usage: macho-slices.sh FILE" >&2; exit 2; }
f="$1"
# platform: `lipo -info` exists on every macOS; -archs does not exist on 10.9. It prints either
#           "Architectures in the fat file: F are: a b" or "Non-fat file: F is architecture: a".
_tmp="${TMPDIR:-/tmp}"
t="$(mktemp -d "${_tmp%/}/macho-slices.XXXXXX")"; trap 'rm -rf "$t"' EXIT
# platform: a bash 3.2 sh (10.9's, and this Mac's) reports a missing command inside $( ) under set -e as
#           status 1, not 127, so a reader that is not there is checked by name. A file that is not Mach-O is
#           exit 1; a reader that is missing, or fails on a file its sibling reader already read, is exit 4,
#           naming the reader and replaying its own error, so the guard fails closed instead of reading it
#           as "not Mach-O".
reader_died() { echo "macho-slices: $1 could not read $f" >&2; cat "$t/err" >&2; exit 4; }
: > "$t/err"
command -v "$LIPO" >/dev/null 2>&1 || reader_died "$LIPO (not found)"
command -v "$OTOOL" >/dev/null 2>&1 || reader_died "$OTOOL (not found)"
# spec: tests/macho_slices.bats "signal" -- a LIPO that refuses the file says it is not Mach-O (exit 1), but one that
#       dies by a signal (status over 128) is a reader that died: apt's llvm-lipo 21.1.8 segfaults on LLVM IR members
shipyard_lipo_should_ask "$f" || exit 1
_li=0; info="$("$LIPO" -info "$f" 2>"$t/err")" || _li=$?
if [ "$_li" -gt 128 ]; then reader_died "$LIPO -info (killed by signal $((_li - 128)))"; fi
[ "$_li" -eq 0 ] || exit 1
: > "$t/err"
case "$info" in
  Architectures*) shipyard_fat_slices "$f" "$t" > "$t/slices" 2>"$t/err" || reader_died "its fat header" ;;
  *) hd="$("$OTOOL" -h "$f" 2>"$t/err")" || reader_died "$OTOOL -h"
     a="$(printf '%s\n' "$hd" | shipyard_mach_header_arch)" || exit 1
     printf '%s\t%s\n' "$a" "$f" > "$t/slices" ;;
esac
while IFS='	' read -r a s; do
  # platform: `otool -hv` prints the header table; the filetype is the 5th column of its data row. An
  #           archive prints one table per member, and every member of one arch shares a filetype.
  hv="$("$OTOOL" -hv "$s" 2>"$t/err")" || reader_died "$OTOOL -hv"
  ft="$(printf '%s\n' "$hv" | awk '$1 ~ /^MH_MAGIC/ {print $5; exit}')"
  [ -n "$ft" ] || exit 1
  # platform: LC_VERSION_MIN_MACOSX carries "version" and "sdk". LC_BUILD_VERSION carries "sdk" BEFORE
  #           "minos", then a tools list whose "version" lines are the LINKER's version -- so minos is
  #           read only from "minos" there, and the pair is emitted when the load command ends.
  lc="$("$OTOOL" -l "$s" 2>"$t/err")" || reader_died "$OTOOL -l"
  printf '%s\n' "$lc" | awk -v a="$a" -v ft="$ft" '
    function flush() { if (inv) { print a, ft, (mn == "" ? "?" : mn), (sd == "" ? "?" : sd); seen = 1 } inv = 0 }
    $1 == "cmd" { flush(); if ($2 == "LC_VERSION_MIN_MACOSX" || $2 == "LC_BUILD_VERSION") { inv = 1; kind = $2; mn = ""; sd = "" } next }
    inv && kind == "LC_VERSION_MIN_MACOSX" && $1 == "version" { mn = $2; next }
    inv && kind == "LC_BUILD_VERSION" && $1 == "minos" { mn = $2; next }
    inv && $1 == "sdk" { sd = $2; next }
    END { flush(); if (!seen) print a, ft, "-", "-" }' | sort -u
done < "$t/slices"
