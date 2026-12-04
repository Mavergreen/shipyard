#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-artifact-test.sh -- bind real shared conformance operations to a complete source-planned distribution; capture producer status before consuming any output.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
mode=${1-};[ $# -gt 0 ] && shift
case "$mode" in produce|verify);;*)exit 2;;esac
root=;plan=;dist=;evidence=;out=;phase=final
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--dist)dist=$2;;--evidence)evidence=$2;;--out)out=$2;;--phase)phase=$2;;*)exit 2;;esac
 shift 2
done
case "$phase" in before-sign|final);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$plan" ] && [ ! -L "$plan" ] && [ -d "$dist" ] && [ -n "$evidence" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
dist=$(CDPATH='' cd "$dist" && pwd -P)
evidence_prepare_path "$dist" || exit 2
case "$evidence" in /*);;*)evidence=$PWD/$evidence;;esac
parent=$(CDPATH='' cd "$(dirname "$evidence")" && pwd -P);evidence=$parent/$(basename "$evidence")
case "$evidence/" in "$root/"*|"$dist/"*)exit 2;;esac
if [ "$mode" = produce ];then
 [ -z "$out" ] && [ ! -e "$evidence" ] && [ ! -L "$evidence" ] || exit 2
else
 [ -d "$evidence" ] && [ ! -L "$evidence" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
 case "$out" in /*);;*)out=$PWD/$out;;esac
 parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
 case "$out/" in "$root/"*|"$dist/"*)exit 2;;esac
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-observation.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
mkdir "$w/home" "$w/tmp"
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
fail() { printf 'artifact-observation: %s\n' "$1" >&2;exit 2; }
artifact_inventory() { sh "$SELF/artifact-inventory.sh" --root "$root" --plan "$w/plan" --dist "$dist" --phase "$phase" "$@"; }
cp "$plan" "$w/plan"
sh "$SELF/release-plan-format.sh" "$w/plan" || exit 2
value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/plan"; }
version=$(value version);repository=$(value repository)
if [ "$phase" = before-sign ];then
 sh "$SELF/release-phase-inventory.sh" --root "$root" --plan "$w/plan" --phase before-sign --out "$w/phase-request.tsv" || exit 2
fi
host_home=${HOME:-$w/home}
case "$host_home/" in "$root/"*)host_home=$w/home;;esac
stevedore=$(env -i PATH="$trusted_path" LC_ALL=C HOME="$host_home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 sh "$scripts/fetch_stevedore.sh") || fail 'pinned native package reader is unavailable'
[ -f "$stevedore" ] && [ -x "$stevedore" ] || exit 2
stevedore_parent=$(CDPATH='' cd "$(dirname "$stevedore")" && pwd -P)
case "$stevedore_parent/" in "$root/"*)fail 'package reader belongs to the candidate source';;esac
stevedore_digest=$(sha "$stevedore")
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$dist" --stevedore "$stevedore" --out "$w/readers" || exit 2
reader_profile=$(sha "$w/readers/profile.tsv")
. "$SELF/artifact-reader-environment.sh"
artifact_reader_environment "$w/readers" || exit 2
# spec: tests/policy-artifact-replay-test.sh -- produce and verification use the same scrubbed native measurement invocation.
collect_facts() {
 awk -F '\t' '$1=="artifact" && $3=="program" {print $4}' "$w/inventory" > "$w/programs" || return 2
 (cd "$root" && env -i PATH="$trusted_path" LC_ALL=C LANG=C TZ=UTC HOME="$w/home" TMPDIR="$w/tmp/" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GITHUB_REPOSITORY="$repository" STEVEDORE="$stevedore" NM="$NM" LIPO="$LIPO" OTOOL="$OTOOL" AR="$AR" STRINGS="$STRINGS" sh "$scripts/artifact-facts.sh" "$dist" "$version" "$root" --programs "$w/programs") < /dev/null
}
if [ "$mode" = produce ];then
 artifact_inventory --out "$w/inventory" || exit 2
 # spec: tests/policy-artifact-test.sh -- the legacy fact protocol has flat whitespace-delimited asset names; unsupported names are not silently omitted.
 awk -F '\t' '$1=="artifact" && $4~/[[:space:]\/]/ {bad=1} END{exit bad ? 2 : 0}' "$w/inventory" || fail 'conformance protocol requires a registered asset-path adapter'
 mkdir -m 700 "$evidence"
 cp "$w/plan" "$evidence/plan.tsv";cp "$w/inventory" "$evidence/inventory.tsv";cp "$w/readers/profile.tsv" "$evidence/readers.tsv"
 [ "$phase" != before-sign ] || cp "$w/phase-request.tsv" "$evidence/phase-request.tsv"
 # spec: tests/policy-artifact-program-test.sh -- program subjects come from the complete source inventory.
 producer_status=0
 collect_facts > "$evidence/facts.txt" 2> "$evidence/producer.log" || producer_status=$?
else
 for file in plan.tsv inventory.tsv readers.tsv facts.txt producer.log consumer.log observation.tsv;do [ -f "$evidence/$file" ] && [ ! -L "$evidence/$file" ] || exit 2;done
 cmp -s "$w/plan" "$evidence/plan.tsv" || exit 2
 if [ "$phase" = before-sign ];then
  [ -f "$evidence/phase-request.tsv" ] && [ ! -L "$evidence/phase-request.tsv" ] || exit 2
  cmp -s "$w/phase-request.tsv" "$evidence/phase-request.tsv" || fail 'before-sign request no longer matches complete source intent'
 fi
 cmp -s "$w/readers/profile.tsv" "$evidence/readers.tsv" || fail 'selected reader context changed since observation'
 sh "$SELF/format.sh" validate "$evidence/observation.tsv" || exit 2
 producer_status=$(awk -F '\t' '$1=="identity" && $2=="producer-status" {print $3}' "$evidence/observation.tsv")
 case "$producer_status" in ''|*[!0-9]*)exit 2;;esac
 [ "$producer_status" -le 255 ] || exit 2
 artifact_inventory --expected "$evidence/inventory.tsv" --out "$w/inventory" || exit 2
fi
consumer_status=not-run;identity_results=;verdict=blocked;reason=fact-producer-failed;status=2
[ "$mode" != produce ] || : > "$evidence/consumer.log"
cat "$evidence/facts.txt" "$evidence/producer.log" > "$w/producer-combined"
producer_class=$(sh "$scripts/run-repo-tests.sh" --classify "$scripts/artifact-facts.sh" "$producer_status" "$w/producer-combined") || exit 2
if [ "$producer_class" = pass ];then
 if [ "$mode" = verify ];then
  replay_status=0
  collect_facts > "$w/replayed-facts" 2> "$w/replayed-producer.log" || replay_status=$?
  cat "$w/replayed-facts" "$w/replayed-producer.log" > "$w/replayed-combined"
  replay_class=$(sh "$scripts/run-repo-tests.sh" --classify "$scripts/artifact-facts.sh" "$replay_status" "$w/replayed-combined") || exit 2
  [ "$replay_class" = pass ] || fail 'fresh native artifact measurement did not complete'
  cmp -s "$evidence/facts.txt" "$w/replayed-facts" || fail 'fresh native artifact facts differ from the saved observation'
 fi
 if awk -F '\t' -f "$SELF/artifact-fact-coverage.awk" "$w/inventory" FS=' ' "$evidence/facts.txt";then
  consumer_status=0
  set -- "$scripts/check-artifact-conformance.sh"
  if [ "$phase" = before-sign ];then
   set -- "$@" --before-sign-request "$w/phase-request.tsv" --inventory "$w/inventory"
  else
   set -- "$@" --identity-observations "$w/identity-results"
  fi
  env -i PATH="$trusted_path" LC_ALL=C LANG=C TZ=UTC HOME="$w/home" TMPDIR="$w/tmp/" GITHUB_REPOSITORY="$repository" sh "$@" < "$evidence/facts.txt" > "$w/consumer.log" 2>&1 || consumer_status=$?
  if [ "$mode" = produce ];then cp "$w/consumer.log" "$evidence/consumer.log";fi
  case "$consumer_status" in
   0)consumer_class=$(sh "$scripts/run-repo-tests.sh" --classify "$scripts/check-artifact-conformance.sh" 0 "$w/consumer.log") || exit 2
     if [ "$consumer_class" = pass ];then verdict=pass;reason=shared-conformance;status=0;else reason=conformance-analyzer-failed;fi;;
   1)verdict=fail;reason=shared-conformance;status=1;;
   *)reason=conformance-unavailable;;
  esac
  if [ "$phase" = final ] && [ "$status" != 2 ];then
   if [ -f "$w/identity-results" ] && [ ! -L "$w/identity-results" ] &&
      sh "$SELF/format.sh" validate "$w/identity-results" &&
      LC_ALL=C awk -F '\t' -v status="$status" '
       $1=="schema" || $1=="end" {next}
       $1=="result" && $2~/^(identifier|bundle-id|launchd-label|base|repository|manifest|manifest-outside-complete|standalone-shape|feed|line|install-path|go-trimpath|standalone-text|standalone-install-name|standalone-exception|variant-inputs-agree)$/ &&
        $3~/^(pass|fail|not-applicable|exempt-with-record)$/ && $4=="dist" {
         if(seen[$2]++ || (status==0 && $3=="fail"))bad=1
         next
       }
       {bad=1}
       END{exit !(seen["identifier"]==1 && seen["bundle-id"]==1 && seen["launchd-label"]==1 && seen["base"]==1 && seen["repository"]==1 && seen["manifest"]==1 && seen["manifest-outside-complete"]==1 && seen["standalone-shape"]==1 && seen["feed"]==1 && seen["line"]==1 && seen["install-path"]==1 && seen["go-trimpath"]==1 && seen["standalone-text"]==1 && seen["standalone-install-name"]==1 && seen["standalone-exception"]==1 && seen["variant-inputs-agree"]==1 && !bad)}
      ' "$w/identity-results";then
    identity_results=$w/identity-results
   else
    verdict=blocked;reason=identity-observations-incomplete;status=2
   fi
  fi
 else reason=fact-coverage-incomplete;fi
fi
artifact_inventory --expected "$evidence/inventory.tsv" --out "$w/after" || exit 2
[ "$stevedore_digest" = "$(sha "$stevedore")" ] || fail 'package reader changed during observation'
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$dist" --stevedore "$stevedore" --out "$w/readers-after" || exit 2
cmp -s "$w/readers/profile.tsv" "$w/readers-after/profile.tsv" || fail 'selected reader context changed during observation'
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
identity() { printf 'identity\t%s\t%s\n' "$1" "$2" >> "$w/report"; }
scope=artifact-conformance-observation;rule_id=artifact-conformance
if [ "$phase" = before-sign ];then scope=artifact-conformance-before-sign-observation;rule_id=artifact-conformance-before-sign;fi
identity scope "$scope";identity execution-authority none
if [ "$phase" = before-sign ];then
 identity phase before-sign;identity phase-request-sha256 "$(sha "$w/phase-request.tsv")"
 identity complete-inventory-sha256 "$(awk -F '\t' '$1=="identity" && $2=="complete-inventory-sha256" {print $3}' "$w/inventory")"
fi
identity release-plan-sha256 "$(sha "$w/plan")";identity inventory-sha256 "$(sha "$w/inventory")"
for key in source-snapshot-sha256 policy-code-sha256 helper-tree-sha256;do identity "$key" "$(value "$key")";done
identity host "$(uname -s)/$(uname -m)";identity stevedore-sha256 "$stevedore_digest"
identity reader-profile-sha256 "$reader_profile"
identity producer-status "$producer_status";identity consumer-status "$consumer_status"
identity facts-sha256 "$(sha "$evidence/facts.txt")";identity producer-log-sha256 "$(sha "$evidence/producer.log")";identity consumer-log-sha256 "$(sha "$evidence/consumer.log")"
printf 'result\t%s\t%s\tdist\t%s\t-\n' "$rule_id" "$verdict" "$reason" >> "$w/report"
if [ -n "$identity_results" ];then
 awk -F '\t' '$1=="result" {print}' "$identity_results" >> "$w/report"
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ "$mode" = produce ];then out=$evidence/observation.tsv
else cmp -s "$w/report" "$evidence/observation.tsv" || fail 'artifact observation does not revalidate';fi
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
