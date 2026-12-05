#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ingredient-notes-route-test.sh -- compose the selected release notes transfer with an unchanged same-job appcast reader.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;entry=;out=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in --root)root=$2;;--entry)entry=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$root")
case "$entry" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)exit 2;;esac
case "${entry#.github/workflows/}" in .*|*[!A-Za-z0-9_.-]*)exit 2;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/ingredient-notes-route.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
hash_file() {
 shasum -a 256 < "$1" > "$w/hash" || return 2
 read -r hash rest < "$w/hash" || return 2
 [ "${#hash}" = 64 ] || return 2
 printf '%s\n' "$hash"
}
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot"
snapshot_sha=$(hash_file "$w/snapshot")
verify() {
 transfer=0
 sh "$SELF/model.sh" notes-transfer --root "$root" --entry "$entry" --out "$w/transfer" || transfer=$?
 [ -f "$w/transfer" ] && sh "$SELF/../format.sh" validate "$w/transfer" || return 2
 if ! awk -F '\t' -v sha="$snapshot_sha" '$1=="identity" && $2=="source-snapshot-sha256" && $3==sha {bound++} END{exit bound!=1}' "$w/transfer";then
  echo 'the shared notes transfer measured a different source snapshot';return 2
 fi
 if [ "$transfer" != 0 ];then
  awk -F '\t' '$1=="result" {printf "%s",$5}' "$w/transfer" > "$w/reason" || return 2
  sh "$SELF/../format.sh" decode < "$w/reason" || return 2
  return "$transfer"
 fi
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$entry" "$w/caller" &&
 sh "$SELF/model.sh" read "$w/caller" --out "$w/caller.tsv" &&
 sh "$SELF/../structured/bind-source.sh" "$w/caller.tsv" "$w/caller" yaml ||
  { echo 'the selected release workflow has no complete native source model';return 2; }
 awk -v transfer_mode=1 -f "$SELF/notes-wiring.awk" "$w/caller.tsv" > "$w/generators" &&
 awk -f "$SELF/notes-transfer.awk" "$w/generators" "$w/caller.tsv" > "$w/binding" ||
  { echo 'the selected notes transfer could not be read back from the same source';return 2; }
 tab=$(printf '\t')
 IFS="$tab" read -r generator notes upload artifact publish relative body < "$w/binding" || return 2
 : > "$w/known"
 for helper in gen_appcast.sh sign_and_appcast.sh assert_appcast_upgradeable.sh artifact-facts.sh check-artifact-conformance.sh assert-tree-clean.sh;do
  if sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "scripts/$helper" "$w/$helper" &&
     cmp -s "$w/$helper" "$SELF/../../$helper";then
   printf '%s\n' "$helper" >> "$w/known"
  fi
 done
 status=0
 awk -v generator="$generator" -v upload="$upload" -v notes="$notes" \
  -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/ingredient-notes-route.awk" "$w/known" "$w/caller.tsv" 2> "$w/error" || status=$?
 case "$status" in
  0)printf 'the generated %s feeds the appcast and the selected shared release body\n' "$notes";;
  3)cat "$w/error";return 1;;
  *)cat "$w/error";return 2;;
 esac
}
status=0
verify > "$w/detail" || status=$?
if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/snapshot" "$w/after";then
 status=2
 echo 'tracked source changed during appraisal of the notes route' > "$w/detail"
fi
case "$status" in
 0)verdict=pass;remedy=-;;
 1)verdict=fail;remedy='route unchanged generated notes through a required appcast step and the selected release body';;
 *)status=2;verdict=blocked;remedy='restore complete supported source for the generated notes and shared appcast route';;
esac
reason=$(cat "$w/detail")
[ -n "$reason" ] || reason='the native appcast notes verification could not complete'
printf 'schema\tshipyard-policy/v1\nidentity\tsource-snapshot-sha256\t%s\nresult\tingredient-changes-reported\t%s\t%s\t%s\t%s\nend\t2\n' \
 "$snapshot_sha" "$verdict" "$(field "$entry")" "$(field "$reason")" "$(field "$remedy")" > "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
