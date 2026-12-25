#!/bin/sh
# platform: host-agnostic -- plain sh over deviations.sh and deviation-reason.sh; runs on 10.9, Linux and a modern Mac
#   usage: objc-exceptions.sh DEVIATIONS_ROOT NAME
#          Prints the Objective-C analyzer's --exceptions list for the shipped binary NAME, its path relative
#          to the shipped root: one "EVIDENCE<TAB>RECORD_ID<TAB>REVIEW_REASON" line for each
#          "- objc-api:<glob>: evidence=<file>#<record id> <reason>" deviation that DEVIATIONS_ROOT's
#          INGREDIENTS.md declares and whose glob matches NAME, through the common matcher. EVIDENCE is the
#          physical path of a plain file inside DEVIATIONS_ROOT. Prints nothing when none matches.
#          assert_binary_compatible.sh builds its list with this script, and a product's own strict run
#          (codex-cli's build/objc-build-evidence.sh) calls it too, so the two excuse the same records; the
#          analyzer still checks each record against the bytes.
#          Exit 0; 2 usage; 4 a malformed declaration, or evidence that is no plain file inside DEVIATIONS_ROOT.
set -eu
[ $# -eq 2 ] && [ -n "$1" ] && [ -n "$2" ] || { echo "usage: objc-exceptions.sh DEVIATIONS_ROOT NAME" >&2; exit 2; }
NAME=$2
fail() { echo "objc-exceptions: $*" >&2; exit 4; }
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/deviation-reason.sh"
top="$(cd "$1" 2>/dev/null && pwd -P)" || fail "$1 is not a directory"
work="$(mktemp -d "${TMPDIR:-/tmp}/objc-exceptions.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# platform: not a pipeline -- a pipeline would hide deviations.sh's failure on a malformed entry
sh "$SELF/deviations.sh" "$top" > "$work/devs" || fail "$1/INGREDIENTS.md declares a malformed deviation (deviations.sh said why above)"
shipyard_deviation_facts < "$work/devs" > "$work/facts"
shipyard_deviation_reasons "$work/facts" objc-api "$NAME" > "$work/reasons"
tab="$(printf '\t')"
# spec: scripts/assert_binary_compatible.sh header -- an exception's proof lives in the repo that declares it:
#       evidence that is absolute, climbs out, is no plain file, or resolves outside DEVIATIONS_ROOT is refused.
while IFS= read -r line; do
  case "$line" in *"$tab"*) fail "objc-api:$NAME: a tab in the declaration" ;; esac
  ref="${line%% *}"; why="${line#* }"
  case "$ref" in evidence=?*#?*) ;; *) fail "objc-api:$NAME: no evidence=<file>#<record id> in: $line" ;; esac
  ref="${ref#evidence=}"; path="${ref%#*}"; id="${ref##*#}"
  case "$path" in /*|..|../*|*/..|*/../*) fail "objc-api:$NAME names evidence $path outside $1" ;; esac
  file="$top/$path"
  [ -f "$file" ] && [ ! -L "$file" ] || fail "objc-api:$NAME names evidence $path, which is not a plain file in $1"
  dir="$(cd "$(dirname "$file")" && pwd -P)"
  case "$dir/" in "$top"/*) ;; *) fail "objc-api:$NAME names evidence $path, which resolves outside $1" ;; esac
  printf '%s\t%s\t%s\n' "$dir/$(basename "$file")" "$id" "$why"
done < "$work/reasons"
