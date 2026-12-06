#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-renovate-path-test.sh -- shared legacy config-location policy accounts for every tracked filename, with frozen declaration evidence and no candidate-code execution.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
case "${1-}" in renovate-path|renovate-shared-preset|renovate-manager-current|automerge-preset-no-repeat|automerge-policy|automerge-exception);;*)exit 2;;esac
id=$1;shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-renovate.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
: > "$w/rows"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/rows"; }
complete() { printf 'schema\tshipyard-policy/v1\n';cat "$w/rows";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/rows")";finished=1; }
tracked() {
 awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
}
read_model() {
 sh "$SELF/structured/read.sh" read-json "$w/config" --out "$w/model" > "$w/reader-output" 2> "$w/reader-error" &&
 LC_ALL=C awk -f "$SELF/structured/validate.awk" "$w/model" > "$w/model-validation" 2>&1 &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$w/config" json
}
check_automerge_policy() {
 if ! tracked scripts/renovate.pin;then
  result not-applicable . 'no shared preset validation pin in this tracked source' -
 elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" scripts/renovate.pin "$w/pin";then
  result blocked scripts/renovate.pin 'preset validation source is not regular or changed' 'restore the frozen Renovate validator pin'
 elif ! tracked default.json;then
  result fail default.json 'shared preset is missing from tracked source' 'restore the canonical default.json'
 elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" default.json "$w/config" || ! read_model;then
  result blocked default.json 'the shared preset cannot be read as unchanged native JSON' 'restore the regular valid shared preset'
 elif awk -F '\t' '
  $1=="map" && $2=="$" {root++}
  $1=="scalar" && $2=="$/automerge" && $3=="boolean" && $4=="true" {merge++}
  $1=="scalar" && $2=="$/ignoreTests" && $3=="boolean" && $4=="false" {wait++}
  $2~/\/(automerge|ignoreTests)$/ && $2!~/^[$]\/(automerge|ignoreTests)$/ {override=1}
  index($2,"$/extends/")==1 {
   if($2=="$/extends/0" && $1=="scalar" && $3=="string" && $4=="config:recommended")recommended++
   else override=1
  }
  END{exit root!=1 || merge!=1 || wait!=1 || recommended!=1 || override}
 ' "$w/model";then
  result pass default.json 'the shared preset enables automerge gated on successful checks for every update type' -
 else
  result fail default.json 'the shared preset weakens or overrides the default green-check automerge policy' 'keep boolean automerge true and ignoreTests false with the canonical inherited preset and no nested overrides'
 fi
}
check_automerge_exception() {
 path=.github/renovate.json
 if ! tracked "$path";then
  result not-applicable . 'no tracked canonical Renovate config' -
 elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/config" || ! read_model;then
  result blocked "$path" 'the Renovate config cannot be read as unchanged native JSON' 'restore the regular valid config'
 elif ! exception=$(awk -f "$SELF/renovate-exception.awk" "$w/model");then
  result fail "$path" 'a merge override has invalid scope, type or a blank explanation' 'use a scoped package rule and explain what can build successfully and still be wrong'
 elif [ "$exception" = ignore-tests ] &&
      awk -F '\t' '$1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
  result blocked "$path" 'ignoring test status requires evidence that the tracked workflows have no build to gate' 'retain test-gated automerge when a build is available'
 else
  result pass "$path" 'merge overrides carry the required scope and explanation, and any check bypass has no tracked workflow' -
 fi
}
if [ "$id" = automerge-policy ];then
 check_automerge_policy
elif [ "$id" = automerge-exception ];then
 check_automerge_exception
else
awk -F '\t' -v id="$id" '
 BEGIN{split("renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 .github/renovate.json .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5",paths," ");for(i in paths)config[paths[i]]=1}
 $1=="subject" && $7=="tracked" && ($2 in config) && (id=="renovate-path" || $2==".github/renovate.json") {print $2 "\t" $3}
' "$snapshot" > "$w/subjects"
if [ ! -s "$w/subjects" ];then
 result not-applicable . 'no tracked config subjects for this contract in the source snapshot' '-';complete;exit 0
fi
if [ "$id" = renovate-path ];then
mkdir "$w/declarations"
: > "$w/deviations"
if [ -e "$root/INGREDIENTS.md" ] || [ -L "$root/INGREDIENTS.md" ];then
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/declarations/INGREDIENTS.md";then
  result blocked INGREDIENTS.md 'deviation declarations are not unchanged regular tracked source' 'restore the source-bound ingredient declarations';complete;exit 0
 fi
 if ! sh "$SELF/../deviations.sh" "$w/declarations" > "$w/deviations";then
  result blocked INGREDIENTS.md 'shared deviation parser refused the declarations' 'give each declaration its valid scope and nonempty reason';complete;exit 0
 fi
fi
. "$SELF/../deviation-reason.sh"
shipyard_deviation_facts < "$w/deviations" > "$w/facts"
tab=$(printf '\t')
while IFS="$tab" read -r path type;do
 if [ "$path" = .github/renovate.json ];then
  if [ "$type" = file ];then
   result pass "$path" 'tracked config location is canonical; contents have separate obligations' '-'
  else
   result blocked "$path" 'canonical config is not regular source' 'replace the link or unsupported source with the tracked config file'
  fi
 else
  reason=$(shipyard_deviation_reason "$w/facts" renovate-path "$path")
  if [ -n "$reason" ];then
   result exempt-with-record "$path" "$reason" 'retain the declared review and exit obligation'
  else
   result fail "$path" 'tracked Renovate config is outside the canonical location' "move $path to .github/renovate.json; merge with an existing canonical file instead of leaving duplicate configs"
  fi
 fi
done < "$w/subjects"
else
 path=.github/renovate.json
 type=$(awk -F '\t' '$1=="subject" && $2==".github/renovate.json" {print $3}' "$snapshot")
 if [ "$type" != file ] || ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/config";then
  result blocked "$path" 'config is not unchanged regular tracked source' 'restore the source-bound canonical config'
 elif ! sh "$SELF/structured/read.sh" read-json "$w/config" --out "$w/model" > "$w/reader-output" 2> "$w/reader-error";then
  result blocked "$path" "strict native JSON reader cannot complete: $(cat "$w/reader-error")" 'restore the reader dependencies and valid JSON with unique keys'
 elif ! LC_ALL=C awk -f "$SELF/structured/validate.awk" "$w/model" > "$w/model-validation" 2>&1;then
  result blocked "$path" 'native JSON reader returned an incomplete or invalid structured model' 'restore the complete shared reader and model validator'
 elif ! sh "$SELF/structured/bind-source.sh" "$w/model" "$w/config" json;then
  result blocked "$path" 'native JSON model belongs to different source bytes, path, or format' 'parse the exact frozen canonical config through the shared native reader'
 elif [ "$id" = renovate-manager-current ];then
  rc=0
  observed=$(awk -f "$SELF/renovate-managers.awk" "$w/model") || rc=$?
  case "$rc" in
   0)result pass "$path" "$observed" '-';;
   1)result fail "$path" "$observed" 'use current managerFilePatterns and a named extraction appropriate to the configured datasource';;
   3)result not-applicable "$path" 'no custom managers are declared' '-';;
   *)result blocked "$path" 'custom manager declarations could not be inspected' 'restore the native Renovate predicate';;
  esac
 elif [ "$id" = automerge-preset-no-repeat ];then
  rc=0
  repeated=$(sh "$SELF/renovate-preset-repeat.sh" "$w/model") || rc=$?
  case "$rc:$repeated" in
   0:)result pass "$path" 'the configuration does not repeat direct shared preset values' '-';;
   1:*)result fail "$path" "the local config repeats shared preset values for $repeated" 'inherit those values or supply a different value for a deliberate override';;
   *)result blocked "$path" 'the shared preset predicate could not complete' 'restore the native predicate and shared default.json';;
  esac
 elif awk -F '\t' '
  $1=="map" && $2=="$" {root++}
  $1=="scalar" && $2=="$/$schema" && $3=="string" && $4=="https://docs.renovatebot.com/renovate-schema.json" {schema++}
  $1=="list" && $2=="$/extends" {extends++}
  index($2,"$/extends/")==1 {
   if($1!="scalar" || $3!="string" || $2!~/^[$]\/extends\/[0-9]+$/)bad=1
   if($1=="scalar" && $3=="string" && $4=="github>Mavergreen/shipyard")preset++
  }
  END{exit root!=1 || schema!=1 || extends!=1 || !preset || bad}
 ' "$w/model";then
  result pass "$path" 'canonical schema and top-level shared preset metadata are valid' '-'
 else
  result fail "$path" 'canonical config lacks valid shared schema or extends metadata' 'set $schema to https://docs.renovatebot.com/renovate-schema.json and include github>Mavergreen/shipyard in the top-level extends string array'
 fi
fi
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
case "$mode" in
 git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current";;
 export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/current";;
 *)exit 2;;
esac
if ! cmp -s "$snapshot" "$w/current";then
 result blocked . 'source changed during config-location inspection' 'check a fresh complete source snapshot'
fi
complete
