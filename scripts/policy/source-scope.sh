#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ownership-test.sh -- authored-source checks exclude only observed immutable vendored namespaces.
set -eu
OUT=;list=no
case "$#:${3:-}" in
 2:) ;;
 3:--list-verified)list=yes;;
 3:--check-declarations)list=declarations;;
 4:--out)OUT=$4;;
 *)exit 2;;
esac
[ -d "$1" ] && [ -r "$2" ] || exit 2
ROOT=$1; SNAPSHOT=$2; w=; finished=0
trap 'st=$?; [ -z "$w" ] || rm -rf "$w"; if [ "$st" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi' EXIT
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
expected="$(awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $3=="file" {print $5}' "$SNAPSHOT")"
if [ ! -e "$ROOT/INGREDIENTS.md" ] && [ ! -L "$ROOT/INGREDIENTS.md" ]; then
  [ -z "$expected" ] || exit 2
  if [ -n "$OUT" ]; then [ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2; cp "$SNAPSHOT" "$OUT" || exit 2; fi
  finished=1; exit 0
fi
[ ! -L "$ROOT/INGREDIENTS.md" ] && [ -f "$ROOT/INGREDIENTS.md" ] && [ -n "$expected" ] || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-source-scope.XXXXXX")"
mkdir "$w/root"
cp "$ROOT/INGREDIENTS.md" "$w/root/INGREDIENTS.md" || exit 2
shasum -a 256 "$w/root/INGREDIENTS.md" > "$w/hash" || exit 2
read -r actual remainder < "$w/hash" || exit 2
[ "$expected" = "$actual" ] || { echo 'source-scope: ingredient declarations changed after snapshot' >&2; exit 2; }
sh "$SELF/../lib/vendored.sh" --list "$w/root" > "$w/vendors" || exit 2
if [ -s "$w/vendors" ] &&
   ! awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $3=="file" && $7=="tracked" {n++} END{exit n!=1}' "$SNAPSHOT";then
 echo 'source-scope: vendored declarations require tracked INGREDIENTS.md' >&2
 exit 2
fi
awk 'NF {component=$NF; sub(/ [^ ]+$/, ""); print $0 "\t" component}' "$w/vendors" > "$w/vendor-fields" || exit 2
: > "$w/verified"
tab="$(printf '\t')"
while IFS="$tab" read -r path component; do
  [ -n "$path" ] || continue
  if [ "$list" = declarations ];then
    encoded=$(printf '%s' "$path" | sh "$SELF/format.sh" encode) || exit 2
    rc=0
    proof=$(sh "$SELF/ownership.sh" --declaration "$ROOT" "$SNAPSHOT" "$path" "$component") || rc=$?
    case "$rc" in
      0)verdict=pass;;
      1)verdict=fail;;
      2)verdict=blocked;proof='tracked directory or component pin changed or could not be read';;
      *)exit 2;;
    esac
    printf '%s\t%s\t%s\n' "$encoded" "$verdict" "$proof" || exit 2
    continue
  fi
  sh "$SELF/ownership.sh" "$ROOT" "$SNAPSHOT" "$path" "$component" > "$w/tree-hash" || exit 2
  printf '%s/' "$path" | sh "$SELF/format.sh" encode >> "$w/verified" || exit 2
  printf '\n' >> "$w/verified"
done < "$w/vendor-fields"
if [ -n "$OUT" ]; then
  [ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2
  awk -F '\t' '
    FILENAME==ARGV[1] {prefix[++np]=$0; next}
    $1=="schema" {print; next}
    $1=="end" {print "end\t" n; next}
    {
      if($1=="subject" || $1=="index-diff")for(i=1;i<=np;i++)if(index($2,prefix[i])==1)next
      print; n++
    }' "$w/verified" "$SNAPSHOT" > "$w/scoped" || exit 2
  sh "$SELF/format.sh" validate "$w/scoped" || exit 2
  cp "$w/scoped" "$OUT" || exit 2
fi
[ "$list" != yes ] || cat "$w/vendors"
finished=1
