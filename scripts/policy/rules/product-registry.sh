#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-product-registry-test.sh -- registry properties come from frozen source and the shared completed native validator, never parsed diagnostics or executable product declarations.
set -eu
id=${1-};[ $# -gt 0 ] && shift
case "$id" in registry-unique|registry-name-safe|registry-line-identity);;*)exit 2;;esac
root=;snapshot=;kind=auto
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
case "$kind" in auto|product|non-product);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-product-registry.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
mkdir "$w/home"
cp "$snapshot" "$w/source";: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\tscripts/product-names\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" >> "$w/results"; }
source_mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$w/source")
current() {
 case "$source_mode" in
  git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current-$1";;
  export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$w/source" --out "$w/current-$1";;
  *)return 2;;
 esac
}
present() { awk -F '\t' -v path="$1" '$1=="subject" && $2==path {found=1} END{exit !found}' "$w/source"; }
if ! current before || ! cmp -s "$w/source" "$w/current-before";then
 result blocked 'source snapshot is unavailable or changed' 'inspect a fresh complete source snapshot'
elif ! present scripts/product-names;then
 if [ -e "$root/scripts/product-names" ] || [ -L "$root/scripts/product-names" ];then
  result blocked 'registry path is not a source-bound subject' 'restore a regular tracked registry'
 else result not-applicable 'this source has no product registry collection' '-';fi
else
 ready=1
 if ! sh "$SELF/freeze-input.sh" "$root" "$w/source" scripts/product-names "$w/names";then ready=0;fi
 printf '# none\n' > "$w/retiring"
 if present scripts/retiring-cross-names;then
  rm "$w/retiring"
  if ! sh "$SELF/freeze-input.sh" "$root" "$w/source" scripts/retiring-cross-names "$w/retiring";then ready=0;fi
 elif [ -e "$root/scripts/retiring-cross-names" ] || [ -L "$root/scripts/retiring-cross-names" ];then ready=0;fi
 if [ "$ready" = 0 ];then result blocked 'registry inputs are not unchanged regular tracked source' 'restore source-bound registry inputs'
 else
  producer=0
  env -i PATH="$PATH" HOME="$w/home" LC_ALL=C TMPDIR="$w/" MAVERGREEN_PRODUCT_NAMES="$w/names" MAVERGREEN_RETIRING_CROSS_NAMES="$w/retiring" sh "$scripts/product-name.sh" observe > "$w/observed" 2> "$w/error" || producer=$?
  if verdict=$(awk -F '\t' -v producer_status="$producer" -v selected="$id" -f "$SELF/registry-observation.awk" "$w/observed");then
   case "$verdict" in
    pass)result pass 'the native validator completed this registry property' '-';;
    fail)result fail 'the native validator found a registry property violation' 'repair the named registry property with product-name.sh check diagnostics';;
    blocked)result blocked 'the native validator could not measure a complete registry collection' 'restore a nonempty well-formed registry';;
    *)exit 2;;
   esac
  else result blocked 'native registry observations are unavailable or incomplete' 'restore the shared validator and complete registry inputs';fi
 fi
fi
if ! current after || ! cmp -s "$w/source" "$w/current-after";then
 : > "$w/results"
 result blocked 'source changed during registry inspection' 'inspect a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n'
cat "$w/results"
printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
finished=1
