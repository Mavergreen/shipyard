#!/bin/sh
# platform: host-agnostic
#   usage: [LIPO=<lipo>] [OTOOL=<otool>] macho-slices.sh FILE
#          Prints one line per distinct (arch, filetype, minos, sdk) in FILE: "<arch> <filetype> <minos> <sdk>",
#          "-" where a slice records no version load command (a kext), "?" for a missing field. A static
#          archive yields one line per distinct pair across its members. Exit 0 with lines; 1 if FILE is
#          not Mach-O; 2 on a usage error; 4 if a reader (LIPO or OTOOL) is missing or failed on a file
#          the other reader already read, which a caller must not mistake for 1.
#   usage: macho-slices.sh --require-readable FILE
#          The optional mode returns 4 when a native-format candidate cannot be read, including
#          ambiguous archive/fat magic. Ordinary noncandidate data still returns 1. It does not prove ABI safety.
#          --with-signature appends presence or absence of LC_CODE_SIGNATURE for each architecture.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the ONE parser
#       of recorded versions, shared by the compat guard and artifact-facts.sh.
set -eu
. "$(cd "$(dirname "$0")" && pwd)/lib/mach-nm.sh"
LIPO="$(shipyard_mach_tool lipo)"; OTOOL="$(shipyard_mach_tool otool)"
require_readable=0; with_signature=0
while [ $# -gt 1 ];do
 case "$1" in
  --require-readable)require_readable=1;;
  --with-signature)with_signature=1;;
  *)exit 2;;
 esac
 shift
done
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
# spec: tests/policy-packed-reader-test.sh -- member discovery must surface a failed read of a native-format candidate.
magic=
if [ "$require_readable" = 1 ];then
 head -c 4 "$f" > "$t/header" 2> "$t/err" || reader_died 'file header'
 magic=$(od -An -tx1 "$t/header" | tr -d ' \n')
fi
if info="$("$LIPO" -info "$f" 2>"$t/err")";then :;else
 case "$require_readable:$magic" in
  1:cffaedfe|1:cefaedfe|1:feedfacf|1:feedface|1:cafebabe|1:cafebabf|1:bebafeca|1:bfbafeca|1:213c6172)reader_died "$LIPO -info";;
  *)exit 1;;
 esac
fi
archs="$(printf '%s\n' "$info" | sed -n 's/.*: //p' | xargs)"
if [ -z "$archs" ];then
 case "$require_readable:$magic" in
  1:cffaedfe|1:cefaedfe|1:feedfacf|1:feedface|1:cafebabe|1:cafebabf|1:bebafeca|1:bfbafeca|1:213c6172)reader_died "$LIPO -info (empty architecture record)";;
  *)exit 1;;
 esac
fi
for a in $archs; do
  s="$f"
  case "$info" in Architectures*) "$LIPO" -thin "$a" "$f" -output "$t/$a" >/dev/null 2>"$t/err" || reader_died "$LIPO -thin $a"; s="$t/$a" ;; esac
  # platform: `otool -hv` prints the header table; the filetype is the 5th column of its data row. An
  #           archive prints one table per member, and every member of one arch shares a filetype.
  hv="$("$OTOOL" -hv "$s" 2>"$t/err")" || reader_died "$OTOOL -hv"
  ft="$(printf '%s\n' "$hv" | awk '$1 ~ /^MH_MAGIC/ {print $5; exit}')"
  [ -n "$ft" ] || exit 1
  # platform: LC_VERSION_MIN_MACOSX carries "version" and "sdk". LC_BUILD_VERSION carries "sdk" BEFORE
  #           "minos", then a tools list whose "version" lines are the LINKER's version -- so minos is
  #           read only from "minos" there, and the pair is emitted when the load command ends.
  lc="$("$OTOOL" -l "$s" 2>"$t/err")" || reader_died "$OTOOL -l"
  printf '%s\n' "$lc" | awk -v a="$a" -v ft="$ft" -v with_signature="$with_signature" '
    function flush(   row) {
      if (inv) {
        row = a " " ft " " (mn == "" ? "?" : mn) " " (sd == "" ? "?" : sd)
        if (!unique[row]++) rows[++n] = row
      }
      inv = 0
    }
    $1 == "cmd" {
      flush()
      if ($2 == "LC_CODE_SIGNATURE") signature = 1
      if ($2 == "LC_VERSION_MIN_MACOSX" || $2 == "LC_BUILD_VERSION") { inv = 1; kind = $2; mn = ""; sd = "" }
      next
    }
    inv && kind == "LC_VERSION_MIN_MACOSX" && $1 == "version" { mn = $2; next }
    inv && kind == "LC_BUILD_VERSION" && $1 == "minos" { mn = $2; next }
    inv && $1 == "sdk" { sd = $2; next }
    END {
      flush()
      if (!n) rows[++n] = a " " ft " - -"
      suffix = with_signature ? (signature ? " present" : " absent") : ""
      for (i = 1; i <= n; i++) print rows[i] suffix
    }' > "$t/slice-rows" || reader_died 'version and signature parser'
  LC_ALL=C sort -u "$t/slice-rows" || reader_died 'native slice records'
done
