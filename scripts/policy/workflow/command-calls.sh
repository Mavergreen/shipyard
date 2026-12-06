#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-packager-shared-test.sh and tests/check-family-conventions-7-test.sh -- share literal workflow command evidence.
set -eu
LC_ALL=C;export LC_ALL
[ "$#" -eq 2 ] || [ "$#" -eq 3 ] || exit 2
id=$1;original=$2;input=$2;ordinary=${3-}
case "$id" in
 launcher-only) all_runners=0 ;;
 packager-shared|compiler-deviation) all_runners=1 ;;
 *) exit 2 ;;
esac
case "$id:$ordinary" in
 *:) ;;
 packager-shared:workflow|packager-shared:action) ;;
 *) exit 2 ;;
esac
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-workflow-commands.XXXXXX")
trap 'rm -rf "$w"' EXIT
if [ -n "$ordinary" ]; then
 [ -f "$original" ] && [ ! -L "$original" ] || exit 2
 input=$w/source.yml
 cp "$original" "$input" || exit 2
fi
sh "$SELF/model.sh" read "$input" --out "$w/model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/model" "$input" yaml || exit 2
: > "$w/findings"
if [ -n "$ordinary" ]; then
 awk -v role="$ordinary" -f "$SELF/legacy-packager-yaml.awk" "$w/model" "$input" > "$w/findings" || exit 2
fi
awk -v all_runners="$all_runners" -v include_composite="$all_runners" -f "$SELF/launcher-runs.awk" "$w/model" > "$w/steps" || exit 2
tab=$(printf '\t')
while IFS="$tab" read -r shell encoded;do
 printf '%s' "$encoded" | sh "$SELF/../format.sh" decode > "$w/command" || exit 2
 awk -v check="$id" -f "$SELF/../../host-tools.awk" "$w/command" > "$w/calls" || exit 2
 if [ -s "$w/calls" ]; then
  [ "$shell" != unknown ] || exit 2
  cat "$w/calls" >> "$w/findings" || exit 2
 fi
done < "$w/steps"
if [ -n "$ordinary" ]; then
 [ ! -L "$original" ] && cmp -s "$original" "$input" || exit 2
fi
cat "$w/findings"
