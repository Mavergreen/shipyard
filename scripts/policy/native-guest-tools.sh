#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-native-guest-clt-test.sh and tests/policy-native-guest-python-test.sh -- expose one portable guest tool review against a frozen checkout.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 1 ] && [ -d "$1" ] || { printf '%s\n' 'usage: native-guest-tools.sh ROOT' >&2;exit 2; }
root=$(sh "$SELF/repository-root.sh" "$1") || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/native-guest-tools.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/snapshot.sh" --tracked-only --root "$root" --out "$w/before" || exit 2
: > "$w/results"
for rule in no-clt-native no-python-native;do
 sh "$SELF/rules/shell.sh" "$rule" --root "$root" --snapshot "$w/before" > "$w/check" &&
 sh "$SELF/format.sh" validate "$w/check" &&
 awk -F '\t' -v rule="$rule" '
  $1=="schema" || $1=="end" {next}
  $1=="result" && $2==rule {n++;print;next}
  {bad=1}
  END{exit bad || !n}
 ' "$w/check" >> "$w/results" || exit 2
done
if ! sh "$SELF/snapshot.sh" --tracked-only --root "$root" --out "$w/after" || ! cmp -s "$w/before" "$w/after";then
 printf '%s\n' 'native-guest-tools: tracked checkout changed during the source review' >&2
 exit 2
fi
shasum -a 256 < "$w/before" > "$w/hash" && read -r digest rest < "$w/hash" || exit 2
{
 printf 'schema\tshipyard-policy/v1\nidentity\tsource-snapshot-sha256\t%s\n' "$digest"
 cat "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR+1}' "$w/results")"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
awk -F '\t' '
 $3=="blocked" {blocked=1}
 $3=="fail" {failed=1}
 END{exit blocked ? 2 : failed ? 1 : 0}
' "$w/results"
