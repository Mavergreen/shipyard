#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-rule-metadata-test.sh -- use checked-out policy data to verify registry attachments without trusting candidate implementation.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = rule-explanation-fixtures ] || exit 2
shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-registry-metadata.XXXXXX");trap 'rm -rf "$w"' EXIT
registry=scripts/policy/registry.tsv
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\trule-explanation-fixtures\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
if ! awk -F '\t' '$1=="subject" && $2~/^scripts\/(policy\/(registry|obligations)[.]tsv|policy-check[.]sh)$/ {found=1} END{exit !found}' "$snapshot";then
 result not-applicable . 'no policy source declarations' '-'
elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$registry" "$w/registry";then
 result blocked "$registry" 'policy registry is missing or is not unchanged regular tracked source' 'track the complete policy registry'
else
 tr -d '\000' < "$w/registry" > "$w/registry-clean"
 if ! cmp -s "$w/registry" "$w/registry-clean" ||
    ! sh "$SELF/registry.sh" checkout-metadata --registry "$w/registry" --checkout-snapshot "$snapshot" > "$w/gaps";then
  result blocked "$registry" 'policy registry cannot be read as complete valid metadata' 'restore well-formed tracked registry rows'
 elif [ ! -s "$w/gaps" ];then
  result pass "$registry" 'tracked rule explanations, runners and fixture suites cover the registry' '-'
 else
  tab=$(printf '\t')
  while IFS="$tab" read -r encoded why;do
   subject=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode)
   result fail "$subject" "$why" 'track the rule, explanation and suite together'
  done < "$w/gaps"
 fi
 mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
 set -- --root "$root" --out "$w/current"
 case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
 if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
  : > "$w/results"
  result blocked "$registry" 'source changed during policy registry inspection' 'check a fresh complete source snapshot'
 fi
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
