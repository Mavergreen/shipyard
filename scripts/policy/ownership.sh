#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ownership-test.sh -- declarations alone never exempt source; verify the pin, namespace and tree bytes.
set -eu
[ $# = 4 ] || exit 2
ROOT=$1; SNAPSHOT=$2; prefix=$3; component=$4
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
case "$prefix" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*) exit 2 ;; esac
case "$component" in ''|*[!A-Za-z0-9._-]*|.|..) exit 2 ;; esac
pin=components/$component/version
[ -d "$ROOT/$prefix" ] && [ ! -L "$ROOT/$prefix" ] && [ -f "$ROOT/$pin" ] && [ ! -L "$ROOT/$pin" ] || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/source-ownership.XXXXXX")"; finished=0
trap 'rc=$?; rm -rf "$w"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
sh "$SELF/format.sh" validate "$SNAPSHOT" || exit 2
expected="$(awk -F '\t' -v p="$pin" '$1=="subject" && $2==p && $3=="file" && $7=="tracked" {print $5}' "$SNAPSHOT")"
[ -n "$expected" ] || exit 2
cp "$ROOT/$pin" "$w/pin" || exit 2
shasum -a 256 < "$w/pin" > "$w/hash" || exit 2
read -r actual rest < "$w/hash" || exit 2
[ "$actual" = "$expected" ] || exit 2
sh "$SELF/source-inputs.sh" pin "$w/pin" vendored > "$w/pin-fields" || exit 2
tab="$(printf '\t')"; IFS="$tab" read -r expected profile < "$w/pin-fields" || exit 2
encoded="$(printf '%s/' "$prefix" | sh "$SELF/format.sh" encode)" || exit 2
awk -F '\t' -v p="$encoded" '$1=="subject" && index($2,p)==1 {if($7!="tracked")bad=1; print substr($2,length(p)+1); n++} END {exit (bad || !n) ? 2 : 0}' "$SNAPSHOT" > "$w/expected-raw" || exit 2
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
