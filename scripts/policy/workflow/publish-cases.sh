#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-publish-eligible-test.sh -- bind each publication scenario to actual trigger applicability from the native workflow reader.
set -eu
LC_ALL=C;export LC_ALL
[ "$#" = 2 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
model=$1;contexts=$2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publish-cases.XXXXXX");trap 'rm -rf "$w"' EXIT
awk -f "$SELF/concurrency-cases.awk" "$model" > "$w/events"
awk -F '\t' '
 $1=="scalar" && $2~/^[$]\/cases\/[0-9]+\/(name|context\/github\/(event_name|ref|base_ref))$/ {
  split($2,parts,"/");i=parts[3];cases[i]=1
  if($3!="string" || $4=="")bad=1
  else if(parts[4]=="name")name[i]=$4
  else if(parts[6]=="event_name")event[i]=$4
  else if(parts[6]=="ref")ref[i]=$4
  else base[i]=$4
 }
 END {
  for(i in cases) {
   n++
   if(name[i]=="" || names[name[i]]++ || event[i]!~/^[a-z][a-z_]*$/ || ref[i]=="")bad=1
   print name[i] "\t" event[i] "\t" ref[i] "\t" (base[i]==""?"-":base[i])
  }
  if(bad || !n)exit 2
 }
' "$contexts" > "$w/inputs"
awk -F '\t' 'FILENAME==ARGV[1] {scenario[$2]=1;next} !($1 in scenario) {missing=1} END{exit missing?2:0}' "$w/inputs" "$w/events" || exit 2
tab=$(printf '\t')
while IFS="$tab" read -r name event encoded_ref encoded_base;do
 ref=$(printf '%s' "$encoded_ref" | sh "$SELF/../format.sh" decode)
 base=
 if [ "$encoded_base" != - ];then base=refs/heads/$(printf '%s' "$encoded_base" | sh "$SELF/../format.sh" decode);fi
 sh "$SELF/model.sh" applicable --model "$model" --event "$event" --ref "$ref" --base-ref "$base" \
   --default-ref refs/heads/main > "$w/applicable" || exit 2
 SHIPYARD_SCENARIO_NAME=$name awk -F '\t' '
  BEGIN {name=ENVIRON["SHIPYARD_SCENARIO_NAME"]}
  $1=="applicable" && ($2=="yes" || $2=="no") {print "trigger\t" name "\t" $2;n++}
  END{exit n!=1}
 ' "$w/applicable" || exit 2
done < "$w/inputs"
