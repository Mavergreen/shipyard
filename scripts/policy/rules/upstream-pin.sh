#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-upstream-pin-test.sh -- verify a tracked default pin using the same reader as version.sh.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
SCRIPTS=$(CDPATH='' cd "$SELF/.." && pwd -P)
[ "${1:-}" = upstream-pin ] || exit 2
shift
root=;snapshot=;ordinary=0
while [ "$#" -gt 0 ];do
 if [ "$1" = --ordinary ];then ordinary=1;shift;continue;fi
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] || exit 2
case "$ordinary" in
 0) [ -r "$snapshot" ] || exit 2 ;;
 1) [ -z "$snapshot" ] || exit 2 ;;
esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-upstream-pin.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tupstream-pin\t%s\t%s\t%s\t%s\n' "$1" "$2" "$(field "$3")" "$(field "$4")" > "$w/results"
}
# spec: tests/check-family-conventions-1-test.sh -- ordinary validation binds only the named pin and declaration inputs.
ordinary_index() {
 sh "$SELF/git-read.sh" "$root" ls-files --stage -- \
  INGREDIENTS.md UPSTREAM_VERSION build/derive-upstream-version.sh scripts/derive-upstream-version.sh
}
if [ "$ordinary" = 1 ];then
 ordinary_index > "$w/index" || exit 2
 : > "$w/copied"
fi
tracked() {
 if [ "$ordinary" = 1 ];then
  awk -F '\t' -v path="$1" '$2==path {found=1} END{exit !found}' "$w/index"
 else
  awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
 fi
}
ordinary_file() (
 path=$1;parent=${path%/*}
 [ "$parent" = "$path" ] || [ ! -L "$root/$parent" ] || exit 1
 [ ! -L "$root/$path" ] && [ -f "$root/$path" ] && [ -r "$root/$path" ] || exit 1
 awk -F '\t' -v path="$path" '
  $2==path {n++; if($1~/^100(644|755) [0-9a-f]+ 0$/)regular++}
  END{exit n!=1 || regular!=1}
 ' "$w/index"
)
freeze_pin_input() {
 if [ "$ordinary" = 1 ];then
  ordinary_file "$1" && cp "$root/$1" "$2" && printf '%s\t%s\n' "$1" "$2" >> "$w/copied"
 else
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$1" "$2"
 fi
}
declare_version() {
 freeze_pin_input INGREDIENTS.md "$w/INGREDIENTS.md" &&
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
 if ! freeze_pin_input UPSTREAM_VERSION "$w/UPSTREAM_VERSION";then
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
   if freeze_pin_input "$hook" "$w/hook";then
    result not-applicable UPSTREAM_VERSION 'the declared port uses tracked upstream derivation' -
   else
    result blocked UPSTREAM_VERSION 'the tracked derivation hook is unavailable' 'restore an unchanged regular tracked derivation hook'
   fi
   break
  fi
 done
 [ -s "$w/results" ] || result fail UPSTREAM_VERSION 'the declared port has no tracked root pin or derivation hook' 'commit the bare upstream pin or its shared derivation hook'
fi
if [ "$ordinary" = 1 ];then
 ordinary_unchanged() {
  ordinary_index > "$w/current" && cmp -s "$w/index" "$w/current" || return 1
  tab=$(printf '\t')
  while IFS="$tab" read -r path copy;do
   ordinary_file "$path" && cmp -s "$root/$path" "$copy" || return 1
  done < "$w/copied"
 }
 if ! ordinary_unchanged;then
  result blocked UPSTREAM_VERSION 'source changed during upstream pin inspection' 'check a stable upstream declaration'
 fi
 awk -F '\t' '
  $3=="fail" || $3=="blocked" {printf "%s: %s\n",$4,$5;bad=1}
  END{exit bad?1:0}
 ' "$w/results"
 exit
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 result blocked UPSTREAM_VERSION 'source changed during upstream pin inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t1\n'
