#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-bindings-test.sh -- reviewed opaque operation classifications bind the complete workflow and source snapshot; they do not certify behavior.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;model=;contracts=;out=;closure=;entry=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--model)model=$2;;--contracts)contracts=$2;;--out)out=$2;;--closure)closure=$2;;--entry)entry=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -f "$model" ] && [ -n "$contracts" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-bindings.XXXXXX");pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
cp "$snapshot" "$w/snapshot";cp "$model" "$w/model"
resolved_calls=/dev/null
if [ -n "$closure" ] || [ -n "$entry" ];then
 sh "$SELF/validate-closure.sh" --root "$root" --snapshot "$w/snapshot" --entry "$entry" --closure "$closure" --out "$w/closure" || exit 2
fi
sh "$SELF/../format.sh" validate "$w/snapshot"
awk -f "$SELF/../structured/validate.awk" "$w/model"
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current"
cmp -s "$w/current" "$w/snapshot" || { echo 'workflow-bindings: source changed after snapshot' >&2;exit 2; }
contracts_ep=$(printf '%s' "$contracts" | sh "$SELF/../format.sh" encode)
sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$contracts_ep" "$w/contracts"
tr -d '\000' < "$w/contracts" > "$w/nonul";cmp -s "$w/contracts" "$w/nonul" || exit 2
awk -F '\t' '
 function fail(message) {print "workflow-bindings: " message > "/dev/stderr";bad=1}
 function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-workflow-contracts/v1")fail("unknown contract schema");next}
 {
  if(done) {fail("data after completion");next}
  for(i=1;i<=NF;i++)if(!field($i))fail("malformed field")
  if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2!=n)fail("wrong completion count");done=1;next};n++
  if($1=="identity") {
   if(NF!=3 || identities[$2]++)fail("invalid identity")
   if($2=="source-path") {if($3!~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/ || $3~/^\/|(^|\/)\.\.?($|\/)|\/\//)fail("invalid workflow path");path=$3}
   else if($2=="source-sha256") {if(length($3)!=64 || $3!~/^[a-f0-9]+$/)fail("invalid source digest");sha=$3}
   else fail("unknown identity")
  } else if($1=="operation") {
   if(NF!=5 || $2!~/^[A-Za-z_][A-Za-z_0-9-]*$/ || $3!~/^(0|[1-9][0-9]*)$/ || $4!~/^(source|version|build|portable-proof|artifact-proof|native-proof|modern-smoke|sign|key-scan|collect|publish|reuse|auxiliary)$/ || $5!="reviewed-product" || covered[$2,$3]++)fail("invalid operation or unsupported producer contract")
   print $0;operations++
  } else fail("unknown record")
 }
 END {if(!done || !operations || !identities["source-path"] || !identities["source-sha256"])fail("incomplete contract");if(bad)exit 2}
' "$w/contracts" > "$w/operations"
source_path=$(awk -F '\t' '$1=="identity" && $2=="source-path" {print $3}' "$w/contracts")
source_sha=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/contracts")
if [ -n "$closure" ];then
 awk -F '\t' -v source="$source_path" '$1=="workflow" && $2==source {found=1} END{exit !found}' "$w/closure/manifest.tsv" || exit 2
 awk -F '\t' -v source="$source_path" '$1=="call" && $2==source {if($4!="local")exit 2;print $3 "\t" $5}' "$w/closure/manifest.tsv" > "$w/resolved-calls" || exit 2
 resolved_calls=$w/resolved-calls
fi
model_sha=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/model")
[ "$source_sha" = "$model_sha" ] || { echo 'workflow-bindings: stale workflow source identity' >&2;exit 2; }
sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$source_path" "$w/source"
shasum -a 256 < "$w/source" > "$w/hash";read -r actual rest < "$w/hash"
[ "$actual" = "$source_sha" ] || exit 2
# spec: tests/policy-workflow-bindings-test.sh -- reparse frozen bytes so fabricated models cannot assign unrelated steps to reviewed source.
sh "$SELF/model.sh" read "$w/source" --out "$w/observed-model"
awk -F '\t' '$1~/^(map|list|scalar)$/' "$w/model" > "$w/expected-nodes"
awk -F '\t' '$1~/^(map|list|scalar)$/' "$w/observed-model" > "$w/observed-nodes"
cmp -s "$w/expected-nodes" "$w/observed-nodes" || exit 2
sh "$SELF/../decisions.sh" --root "$root" --snapshot "$w/snapshot" --out "$w/decisions" || { echo 'workflow-bindings: scoped review decisions are unavailable' >&2;exit 2; }
sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" compatibility-decisions.tsv "$w/review"
shasum -a 256 < "$w/contracts" > "$w/hash";read -r contract_sha rest < "$w/hash"
evidence=$(awk -F '\t' -v subject="$contracts_ep" -v digest="$contract_sha" '$1==subject && $2==digest {print $5;n++} END {if(n!=1)exit 2}' "$w/review") || { echo 'workflow-bindings: reviewed classification is missing or stale' >&2;exit 2; }
sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$evidence" "$w/evidence"
shasum -a 256 < "$w/evidence" > "$w/hash";read -r evidence_sha rest < "$w/hash"
awk -F '\t' '
 FILENAME==ARGV[1] {calls[$1]=$2;next}
 FILENAME==ARGV[2] {if($1=="operation") {roles[$2,$3]=$4;producers[$2,$3]=$5;order[++n]=$2 SUBSEP $3};next}
 $1=="scalar" && $2~/^\$\/jobs\/[^\/]+\/uses$/ {split($2,p,"/");if(calls[p[3]]=="" || $4!="./" calls[p[3]]) {print "workflow-bindings: unresolved reusable workflow operation" > "/dev/stderr";bad=1}}
 $1=="scalar" && $2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+\/(run|uses)$/ {split($2,p,"/");executables[p[3],p[5]]++}
 $1=="map" && $2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+$/ {split($2,p,"/");job=p[3];i=p[5];actual[job,i]=1;if(!((job SUBSEP i) in roles)) {print "workflow-bindings: unclassified operation " job "/" i > "/dev/stderr";bad=1}}
 END {
  for(key in actual)if(executables[key]!=1) {print "workflow-bindings: step requires exactly one run or uses entry" > "/dev/stderr";bad=1}
  for(i=1;i<=n;i++)if(!(order[i] in actual)) {print "workflow-bindings: classification names no executable operation" > "/dev/stderr";bad=1}
  if(bad)exit 2
  for(i=1;i<=n;i++) {split(order[i],p,SUBSEP);print "classification\t" p[1] "\t" p[2] "\t" roles[order[i]] "\treviewed\t" producers[order[i]]}
 }
' "$resolved_calls" "$w/operations" "$w/observed-model" > "$w/classifications"
printf 'schema\tshipyard-workflow-bindings/v1\n' > "$w/result"
for kind in snapshot contracts review evidence;do
 shasum -a 256 < "$w/$kind" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$kind" "$digest" >> "$w/result"
done
printf 'identity\tsource-sha256\t%s\n' "$source_sha" >> "$w/result"
cat "$w/classifications" >> "$w/result"
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/result")" >> "$w/result"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/result" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
