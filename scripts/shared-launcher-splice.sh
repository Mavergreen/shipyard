#!/bin/sh
# platform: host-agnostic
#   usage: shared-launcher-splice.sh FILE
#          Replaces the region of FILE (an agent installer) from its begin marker through its end
#          marker, both lines included, with templates/shared-launcher.sh, keeping everything else
#          and the file's mode. FILE must hold exactly one begin marker and, after it, exactly one end
#          marker: anything else is refused (exit 2) with FILE unchanged. To adopt the template, put
#          the two marker lines (the template's first and last) around the copy being replaced, then
#          run this. Fleet's shared-launcher-canonical holds the region to the template byte for byte.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
T="$SELF/templates/shared-launcher.sh"
die() { echo "shared-launcher-splice: $*" >&2; exit 2; }
[ "$#" -eq 1 ] || die "usage: shared-launcher-splice.sh FILE"
f="$1"
[ -f "$f" ] || die "$f: no such file"
[ -f "$T" ] || die "no template at $T"
begin="$(sed -n 1p "$T")"; end="$(sed -n '$p' "$T")"
nb="$(grep -cxF "$begin" "$f" || :)"; ne="$(grep -cxF "$end" "$f" || :)"
[ "$nb" -gt 0 ] || die "$f: no begin marker (a line that is exactly: $begin)"
[ "$nb" -eq 1 ] || die "$f: more than one begin marker ($nb)"
[ "$ne" -gt 0 ] || die "$f: no end marker (a line that is exactly: $end)"
[ "$ne" -eq 1 ] || die "$f: more than one end marker ($ne)"
lb="$(grep -nxF "$begin" "$f" | cut -d: -f1)"; le="$(grep -nxF "$end" "$f" | cut -d: -f1)"
[ "$le" -gt "$lb" ] || die "$f: the end marker before the begin marker (lines $le and $lb)"
tmp="$f.splice.$$"
trap 'rm -f "$tmp"' EXIT
cp -p "$f" "$tmp"
{ [ "$lb" -eq 1 ] || sed -n "1,$((lb - 1))p" "$f"; cat "$T"; sed -n "$((le + 1)),\$p" "$f"; } > "$tmp"
mv "$tmp" "$f"
trap - EXIT
