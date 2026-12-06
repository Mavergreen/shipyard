#!/bin/sh
# platform: host-agnostic
# spec: tests/package-inputs-test.sh -- preserve the downloaded tree and publish only an exact restored copy.
set -eu
LC_ALL=C
export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=${SELF%/*}
fail() { printf 'restore-executable-tree: %s\n' "$*" >&2;exit 2; }
[ "$#" -ge 4 ] || fail 'usage: restore-executable-tree.sh DOWNLOADED PRODUCER_SNAPSHOT DESTINATION BIN_PATH...'
input=$1
receipt=$2
destination=$3
shift 3
[ -d "$input" ] && [ ! -L "$input" ] || fail 'the downloaded tree must be a directory without links'
[ -f "$receipt" ] && [ ! -L "$receipt" ] || fail 'a regular producer snapshot is required'
root=$(CDPATH='' cd "$input" && pwd -P) || fail 'cannot resolve the downloaded tree'
destination_parent=$(CDPATH='' cd "$(dirname "$destination")" && pwd -P) || fail 'the destination parent is unavailable'
temporary=$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P) || fail 'scratch is unavailable'
case "$destination_parent/" in "$root/"*)fail 'the destination must be outside the downloaded tree';;esac
case "$temporary/" in "$root/"*)fail 'scratch must be outside the downloaded tree';;esac
[ ! -e "$destination" ] && [ ! -L "$destination" ] || fail 'the destination already exists'
work=$(mktemp -d "$temporary/restore-executable-tree.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp "$receipt" "$work/producer.tsv" || fail 'cannot capture the producer snapshot'
sh "$SELF/format.sh" validate "$work/producer.tsv" || fail 'invalid producer snapshot'
printf '%s\n' "$@" > "$work/executables"
awk -F '\t' '
 BEGIN{OFS=FS}
 NR==FNR {
  if($0!~/^bin\/[a-zA-Z0-9][a-zA-Z0-9_.-]*$/ || $0 in wanted)bad=1
  wanted[$0]=1
  next
 }
 $1=="subject" && $2 in wanted {
  if($3!="file" || $4!="755" || seen[$2]++)bad=1
  $4="644"
 }
 {print}
 END {
  for(probe in wanted)if(!seen[probe])bad=1
  exit bad ? 2 : 0
 }
' "$work/executables" "$work/producer.tsv" > "$work/expected-download.tsv" ||
 fail 'the producer snapshot must name every declared executable at mode 0755'
sh "$SELF/regular-output-tree.sh" "$root" || fail 'the downloaded tree contains links or unsupported entries'
sh "$SELF/snapshot.sh" --tree --root "$root" --out "$work/download.tsv" || fail 'cannot measure the downloaded tree'
cmp -s "$work/expected-download.tsv" "$work/download.tsv" || fail 'the download bytes or modes differ from the producer snapshot'
sh "$scripts/stage-package-inputs.sh" --out "$work/restored" --copy "$root" . >/dev/null ||
 fail 'cannot stage a copy of the download'
sh "$SELF/regular-output-tree.sh" "$work/restored" || fail 'the staged tree contains links or unsupported entries'
sh "$SELF/snapshot.sh" --tree --root "$work/restored" --out "$work/before-modes.tsv" || fail 'cannot measure the staged tree'
cmp -s "$work/download.tsv" "$work/before-modes.tsv" || fail 'the staged copy differs from the download'
for executable do
 chmod 755 "$work/restored/$executable" || fail "cannot restore the mode of $executable"
done
sh "$SELF/snapshot.sh" --tree --root "$work/restored" --out "$work/restored.tsv" || fail 'cannot measure the restored tree'
cmp -s "$work/producer.tsv" "$work/restored.tsv" || fail 'the restored tree differs from the producer snapshot'
cmp -s "$receipt" "$work/producer.tsv" || fail 'the producer snapshot changed during verification'
sh "$scripts/stage-package-inputs.sh" --out "$destination" --copy "$work/restored" .
