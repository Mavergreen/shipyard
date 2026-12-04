#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-upstream-pin-test.sh -- verify a tracked default pin using the same reader as version.sh.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
SCRIPTS=$(CDPATH='' cd "$SELF/.." && pwd -P)
[ "${1:-}" = upstream-pin ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-upstream-pin.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tupstream-pin\t%s\t%s\t%s\t%s\n' "$1" "$2" "$(field "$3")" "$(field "$4")" > "$w/results"
}
tracked() {
 awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
}
declare_version() {
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/INGREDIENTS.md" &&
 sh "$SCRIPTS/versioning.sh" --root "$w" > "$w/declaration"
}
pin_value() (
 MAVERICKS_ROOT=$w
 MAVERICKS_UPSTREAM_FILE=$w/UPSTREAM_VERSION
 SELF=$SCRIPTS
 . "$SCRIPTS/lib.sh"
 upstream_version
)
read_pin() {
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" UPSTREAM_VERSION "$w/UPSTREAM_VERSION";then
  result blocked UPSTREAM_VERSION 'the tracked upstream pin is unavailable' 'restore an unchanged regular tracked input'
 elif ! value=$(pin_value);then
  result blocked UPSTREAM_VERSION 'the shared upstream reader failed' 'restore the shared version reader'
 elif ! printf '%s\n' "$value" | awk '/^[0-9][A-Za-z0-9._+-]*$/ {ok=1} END{exit !ok}' ||
      ! awk -v value="$value" 'NR==1 && $0==value {ok=1} END{exit NR!=1 || !ok}' "$w/UPSTREAM_VERSION" ||
      ! git check-ref-format "refs/tags/$value-mavericks.1";then
  result fail UPSTREAM_VERSION 'the pin must contain exactly one bare upstream version' 'write a numeric-leading version without the v prefix or extra whitespace'
 else
  result pass UPSTREAM_VERSION 'the shared version reader resolves the single tracked bare pin' -
 fi
}
if ! tracked INGREDIENTS.md;then
 result not-applicable UPSTREAM_VERSION 'no tracked version declaration' -
elif ! declare_version;then
 result blocked INGREDIENTS.md 'the tracked version declaration could not be read' 'restore readable declared versioning'
elif ! awk -F '\t' '$2~/^(port|counter)$/ && ($3=="" || $3=="UPSTREAM_VERSION") {found=1} END{exit !found}' "$w/declaration";then
 result not-applicable UPSTREAM_VERSION 'no declared scheme consumes the default root pin' -
elif tracked UPSTREAM_VERSION;then
 read_pin
elif awk -F '\t' '$2=="counter" && ($3=="" || $3=="UPSTREAM_VERSION") {found=1} END{exit !found}' "$w/declaration";then
 result fail UPSTREAM_VERSION 'the counter scheme requires a tracked root pin' 'commit the bare upstream line'
else
 for hook in build/derive-upstream-version.sh scripts/derive-upstream-version.sh;do
  if tracked "$hook";then
   if sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$hook" "$w/hook";then
    result not-applicable UPSTREAM_VERSION 'the declared port uses tracked upstream derivation' -
   else
    result blocked UPSTREAM_VERSION 'the tracked derivation hook is unavailable' 'restore an unchanged regular tracked derivation hook'
   fi
   break
  fi
 done
 [ -s "$w/results" ] || result fail UPSTREAM_VERSION 'the declared port has no tracked root pin or derivation hook' 'commit the bare upstream pin or its shared derivation hook'
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 result blocked UPSTREAM_VERSION 'source changed during upstream pin inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t1\n'
