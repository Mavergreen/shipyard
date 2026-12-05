#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ownership-test.sh -- declarations alone never exempt source; verify the pin, namespace and tree bytes.
set -eu
declaration=0
case "$#:${1:-}" in
 4:*);;
 5:--declaration)declaration=1;shift;;
 *)exit 2;;
esac
ROOT=$1; SNAPSHOT=$2; prefix=$3; component=$4
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
invalid() {
 if [ "$declaration" = 1 ];then printf '%s\n' "$1";exit 1;fi
 printf 'ownership: %s\n' "$1" >&2
 exit 2
}
case "$prefix" in ''|/*|.|..|../*|*/../*|*/..|*/./*|*/.|./*|*//*)invalid 'the declared path must be a literal checkout directory';;esac
case "$component" in ''|*[!A-Za-z0-9._-]*|.|..)invalid 'the declaration must name one component pin';;esac
pin=components/$component/version
w="$(mktemp -d "${TMPDIR:-/tmp}/source-ownership.XXXXXX")"; finished=0
trap 'rc=$?; rm -rf "$w"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
sh "$SELF/format.sh" validate "$SNAPSHOT" || exit 2
encoded="$(printf '%s/' "$prefix" | sh "$SELF/format.sh" encode)" || exit 2
if ! VENDORED_PATH="$encoded" awk -F '\t' 'BEGIN{p=ENVIRON["VENDORED_PATH"]} $1=="subject" && index($2,p)==1 && $7=="tracked" {found=1} END{exit !found}' "$SNAPSHOT";then
 invalid 'the declared path is not a tracked directory'
fi
[ -d "$ROOT/$prefix" ] && [ ! -L "$ROOT/$prefix" ] || exit 2
checkout=$(CDPATH='' cd "$ROOT" && pwd -P) || exit 2
tree=$(CDPATH='' cd "$ROOT/$prefix" && pwd -P) || exit 2
[ "$tree" = "${checkout%/}/$prefix" ] || invalid 'the declared path traverses a symbolic link'
if ! awk -F '\t' -v p="$pin" '$1=="subject" && $2==p && $3=="file" && $7=="tracked" {found=1} END{exit !found}' "$SNAPSHOT";then
 invalid "$pin is not a tracked regular component pin"
fi
sh "$SELF/freeze-input.sh" "$ROOT" "$SNAPSHOT" "$pin" "$w/pin" || exit 2
if ! sh "$SELF/source-inputs.sh" pin "$w/pin" vendored > "$w/pin-fields";then
 invalid "$pin does not contain a valid TREE_SHA256 and tree format"
fi
tab="$(printf '\t')"; IFS="$tab" read -r expected profile < "$w/pin-fields" || exit 2
if [ "$declaration" = 1 ];then
 printf 'tracked directory and component pin %s declare a vendored tree\n' "$pin"
 finished=1;exit 0
fi
VENDORED_PATH="$encoded" awk -F '\t' 'BEGIN{p=ENVIRON["VENDORED_PATH"]} $1=="subject" && index($2,p)==1 {if($7!="tracked")bad=1; print substr($2,length(p)+1); n++} END {exit (bad || !n) ? 2 : 0}' "$SNAPSHOT" > "$w/expected-raw" || exit 2
LC_ALL=C sort "$w/expected-raw" > "$w/expected" || exit 2
(cd "$ROOT/$prefix" && find . \( -type f -o -type l \) -print) > "$w/actual-raw" || exit 2
LC_ALL=C awk '{sub(/^[.]\//, ""); gsub(/%/,"%25"); gsub(/\t/,"%09"); gsub(/\r/,"%0D"); print}' "$w/actual-raw" > "$w/actual-encoded" || exit 2
LC_ALL=C sort "$w/actual-encoded" > "$w/actual" || exit 2
cmp -s "$w/expected" "$w/actual" || { echo "ownership: ignored or untracked input in $prefix" >&2; exit 2; }
actual="$(sh "$SELF/tree-digest.sh" --snapshot "$SNAPSHOT" --prefix "$prefix")" || exit 2
if [ "$actual" != "$expected" ]; then
  echo "ownership: $prefix does not match pinned shipyard-tree/v1 identity; unsupported legacy hash formats cannot authorize an exclusion" >&2
  exit 2
fi
printf '%s\n' "$actual"
finished=1
