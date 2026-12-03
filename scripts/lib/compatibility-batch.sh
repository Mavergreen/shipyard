#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-compatibility-batch-test.sh -- complete strict compatibility batches delegate actual checks to the existing native guard and combine actual source-exception usage only after every artifact completes.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
frame=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --subjects)[ -z "$frame" ] || exit 2;frame=$2;;--observations)[ -z "$out" ] || exit 2;out=$2;;*)exit 2;;esac
 shift 2
done
[ -f "$frame" ] && [ ! -L "$frame" ] || exit 2
case "$frame" in /*);;*)frame=$PWD/$frame;;esac
case "${MAVERGREEN_OBJC_STRICT-}" in ''|1);;*)exit 2;;esac
for batch_knob in MAVERGREEN_OBJC_ROOT MAVERGREEN_OBJC_REFERENCES MAVERGREEN_OBJC_BUILD_EVIDENCE MAVERGREEN_OBJC_PROVIDER_PREFIX MAVERGREEN_OBJC_SOURCE_RECEIPT MAVERGREEN_OBJC_SOURCE_ROOT MAVERGREEN_OBJC_CRATE_SOURCES MAVERGREEN_OBJC_SDK_ROOT MAVERGREEN_OBJC_LINK_MAP MAVERGREEN_OBJC_OBJECT_DIRS MAVERGREEN_OBJC_DSYM MAVERGREEN_OBJC_ROOT_KIND MAVERICKS_ALLOW_ARCHS MAVERICKS_POST_10_9_SELECTORS MAVERICKS_ALLOW_SELECTORS MAVERICKS_POST_10_9_SYMBOLS MAVERICKS_ALLOW_GUARDED_WEAK MAVERICKS_REQUIRE_DEFINED_SYMBOLS OBJC_COMPAT MAVERGREEN_DRYDOCK_PREFIX;do
 eval "batch_value=\${$batch_knob-}"
 [ -z "$batch_value" ] || { printf 'compat batch: unsupported ambient input %s\n' "$batch_knob" >&2;exit 2; }
done
w=$(mktemp -d "${TMPDIR:-/tmp}/compat-batch.XXXXXX");pending=
trap 'batch_exit=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$batch_exit"' EXIT
fail() { printf 'compat batch: %s\n' "$2" >&2;exit "$1"; }
sha() { shasum -a 256 < "$1" > "$w/hash" || fail 4 'cannot hash measurement input';read -r digest rest < "$w/hash" || exit 4;printf '%s\n' "$digest"; }
cp "$frame" "$w/frame"
LC_ALL=C tr -d '\000' < "$w/frame" > "$w/filtered" || exit 2
cmp -s "$w/frame" "$w/filtered" || exit 2
: > "$w/artifacts";: > "$w/contexts"
LC_ALL=C awk -F '\t' -v artifacts="$w/artifacts" -v contexts="$w/contexts" '
 function field(s,t){t=s;gsub(/%25/,"",t);return s!="" && t!~/%|[\r\001-\037]/}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-compatibility-inputs/v1")bad=1;next}
 {if(done){bad=1;next};if($1=="end"){if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
  n++
  if($1=="artifact") {
   if(NF!=5 || $2!~/^[a-z][a-z0-9-]*$/ || ids[$2]++ || !field($3) || $3~/^-/ || $4!~/^(x86_64|arm64|arm64 x86_64)$/ || !field($5) || $5~/^-/)bad=1
   count++;print > artifacts
  } else if($1=="context") {
   if(NF!=4 || $3!~/^(references|build-evidence|provider-prefix|source-receipt|source-root|crate-sources|sdk-root|link-map|object-dirs|dsym|root-kind)$/ || seen[$2 SUBSEP $3]++ || !field($4))bad=1
   if($3=="root-kind" && $4!~/^(tree|volume)$/)bad=1
   context_ids[$2]=1;print > contexts
  } else bad=1
 }
 END{for(id in context_ids)if(!(id in ids))bad=1;exit (bad || !done || !count) ? 2 : 0}
' "$w/frame" || fail 2 'malformed, unknown or incomplete input frame'
decode() { printf '%s' "$1" | sh "$SELF/policy/format.sh" decode; }
tab=$(printf '\t')
: > "$w/roots";mkdir "$w/contexts-decoded"
while IFS="$tab" read -r tag id encoded archs root_encoded;do
 binary=$(decode "$encoded") || exit 2;shipped_root=$(decode "$root_encoded") || exit 2
 [ -f "$binary" ] && [ ! -L "$binary" ] && [ -r "$binary" ] && [ -d "$shipped_root" ] || fail 4 'artifact or shipped root is unavailable'
 root_physical=$(CDPATH='' cd "$shipped_root" && pwd -P) || exit 4
 printf '%s\n' "$root_physical" >> "$w/roots"
 : > "$w/contexts-decoded/$id"
done < "$w/artifacts"
while IFS="$tab" read -r tag id key encoded;do
 value=$(decode "$encoded") || exit 2
 case "$key" in
  references|provider-prefix|source-root|crate-sources|sdk-root)[ -d "$value" ] || fail 4 'declared context directory is unavailable';;
  build-evidence|source-receipt|link-map)[ -f "$value" ] && [ ! -L "$value" ] && [ -r "$value" ] || fail 4 'declared context file is unavailable';;
  dsym)[ -e "$value" ] && [ ! -L "$value" ] || fail 4 'declared dSYM is unavailable';;
  object-dirs)
   remaining=$value
   while :;do
    directory=${remaining%%:*};[ -n "$directory" ] && [ -d "$directory" ] || fail 4 'declared object directory is unavailable'
    [ "$remaining" != "${remaining#*:}" ] || break;remaining=${remaining#*:}
   done;;
 esac
 printf '%s\t%s\n' "$key" "$value" >> "$w/contexts-decoded/$id"
done < "$w/contexts"
dev_root=$(CDPATH='' cd "${MAVERICKS_DEVIATIONS_ROOT:-.}" && pwd -P) || exit 4
report_root=${MAVERGREEN_OBJC_REPORT_DIR-}
if [ -n "$report_root" ];then [ -d "$report_root" ] && [ ! -L "$report_root" ] || exit 2;report_root=$(CDPATH='' cd "$report_root" && pwd -P);fi
if [ -n "$out" ];then
 [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
 case "$out" in /*);;*)out=$PWD/$out;;esac
 out_parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || exit 2;out=$out_parent/$(basename "$out")
 case "$out/" in "$dev_root/"*)exit 2;;esac
fi
while IFS= read -r boundary;do
 [ -z "$out" ] || case "$out/" in "$boundary/"*)exit 2;;esac
 [ -z "$report_root" ] || case "$report_root/" in "$boundary/"*)exit 2;;esac
done < "$w/roots"
. "$SELF/deviation-reason.sh"
source_facts() {
 batch_declarations=$(sh "$SELF/deviations.sh" "$dev_root") || fail 4 'source declarations cannot be read'
 printf '%s\n' "$batch_declarations" | shipyard_deviation_facts > "$1"
}
source_facts "$w/declarations"
declarations_digest=$(sha "$w/declarations");frame_digest=$(sha "$w/frame")
mkdir "$w/reports"
batch_prefix=
if awk -F '\t' '$4~/x86_64/ {found=1} END{exit !found}' "$w/artifacts";then
 batch_prefix=$(env -i PATH="$PATH" HOME="${HOME:-$w}" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 sh "$SELF/fetch_drydock.sh" "$SELF/../components/drydock") || fail 4 'pinned strict analyzer is unavailable'
fi
: > "$w/observed";: > "$w/used"
failed=0
while IFS="$tab" read -r tag id encoded archs root_encoded;do
 binary=$(decode "$encoded") || exit 2;shipped_root=$(decode "$root_encoded") || exit 2
 artifact_digest=$(sha "$binary")
 child_reports=$w/reports/$id
 [ -z "$report_root" ] || child_reports=$report_root/$id
 mkdir "$child_reports" || exit 2
 set -- env -i PATH="$PATH" HOME="${HOME:-$w}" LC_ALL=C LANG=C TZ=UTC TMPDIR="${TMPDIR:-/tmp}/" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 MAVERICKS_DEVIATIONS_ROOT="$dev_root" MAVERGREEN_OBJC_STRICT=1 MAVERICKS_ALLOW_ARCHS="$archs" MAVERGREEN_OBJC_ROOT="$shipped_root" MAVERGREEN_OBJC_REPORT_DIR="$child_reports" NM="${NM-}" LIPO="${LIPO-}" OTOOL="${OTOOL-}" STRINGS="${STRINGS-}" AR="${AR-}" SHIPYARD_MG_PREFIX="${SHIPYARD_MG_PREFIX-}"
 [ -z "$batch_prefix" ] || set -- "$@" MAVERGREEN_DRYDOCK_PREFIX="$batch_prefix"
 while IFS="$tab" read -r key value;do
  case "$key" in
   references)variable=MAVERGREEN_OBJC_REFERENCES;;build-evidence)variable=MAVERGREEN_OBJC_BUILD_EVIDENCE;;provider-prefix)variable=MAVERGREEN_OBJC_PROVIDER_PREFIX;;source-receipt)variable=MAVERGREEN_OBJC_SOURCE_RECEIPT;;source-root)variable=MAVERGREEN_OBJC_SOURCE_ROOT;;crate-sources)variable=MAVERGREEN_OBJC_CRATE_SOURCES;;sdk-root)variable=MAVERGREEN_OBJC_SDK_ROOT;;link-map)variable=MAVERGREEN_OBJC_LINK_MAP;;object-dirs)variable=MAVERGREEN_OBJC_OBJECT_DIRS;;dsym)variable=MAVERGREEN_OBJC_DSYM;;root-kind)variable=MAVERGREEN_OBJC_ROOT_KIND;;*)exit 2;;
  esac
  set -- "$@" "$variable=$value"
 done < "$w/contexts-decoded/$id"
 child_status=0
 "$@" sh "$SELF/assert_binary_compatible.sh" --observations "$w/$id.measurement" "$binary" > "$w/$id.out" 2> "$w/$id.error" || child_status=$?
 case "$child_status" in 0|1);;2|4)cat "$w/$id.error" >&2;exit "$child_status";;*)cat "$w/$id.error" >&2;fail 4 'native guard did not complete';;esac
 [ -f "$w/$id.measurement" ] && [ ! -L "$w/$id.measurement" ] || fail 2 'native completion measurement is missing'
 LC_ALL=C tr -d '\000' < "$w/$id.measurement" > "$w/filtered" || exit 2
 cmp -s "$w/$id.measurement" "$w/filtered" || exit 2
 awk -F '\t' -v status="$child_status" -v artifact="$artifact_digest" -v source="$declarations_digest" -v id="$id" -f "$SELF/lib/compatibility-measurement.awk" "$w/declarations" "$w/$id.measurement" > "$w/validated" || fail 2 'native completion measurement is invalid'
 awk -F '\t' '$1=="event" {print $3}' "$w/validated" >> "$w/used"
 awk -F '\t' '$1=="observation" {print}' "$w/validated" >> "$w/observed"
 [ "$child_status" = 0 ] || failed=$((failed+1))
done < "$w/artifacts"
awk -F '\t' 'FILENAME==ARGV[1] {expected[$2]=1;n++;next} {if(NF!=5 || $1!="observation" || !($2 in expected) || seen[$2]++)bad=1;observed++} END{for(id in expected)if(!seen[id])bad=1;exit bad || observed!=n ? 2 : 0}' "$w/artifacts" "$w/observed" || fail 2 'not every artifact completed its native check'
unused=0;declaration=0;: > "$w/unused"
while IFS= read -r fact;do
 declaration=$((declaration+1))
 case "$fact" in 'deviation sdk-pin '*|'deviation sdk-pin:'*)kind=sdk-pin;;'deviation objc-api '*|'deviation objc-api:'*)kind=objc-api;;*)continue;;esac
 grep -qx "$declaration" "$w/used" && continue
 printf 'unused\t%s\t%s\n' "$kind" "$declaration" >> "$w/unused";unused=$((unused+1))
done < "$w/declarations"
source_facts "$w/declarations-after"
cmp -s "$w/declarations" "$w/declarations-after" || fail 4 'source declarations changed during the batch'
cmp -s "$frame" "$w/frame" || fail 2 'input frame changed during the batch'
verdict=pass;status=0
if [ "$failed" != 0 ] || [ "$unused" != 0 ];then verdict=fail;status=1;fi
observed=$(awk 'END{print NR+0}' "$w/observed")
if [ -n "$out" ];then
 printf 'schema\tshipyard-compatibility-observations/v1\nidentity\texecution-authority\tnone\nidentity\tinput-frame-sha256\t%s\nidentity\tdeclarations-sha256\t%s\nidentity\tobjc-mode\tstrict\n' "$frame_digest" "$declarations_digest" > "$w/report"
 cat "$w/observed" "$w/unused" >> "$w/report"
 printf 'summary\t%s\t%s\t%s\t%s\nend\t%s\n' "$verdict" "$observed" "$failed" "$unused" "$((observed+unused+5))" >> "$w/report"
 pending=$(mktemp "$out.pending.XXXXXX") || exit 2;cp "$w/report" "$pending";ln "$pending" "$out" || exit 2;rm "$pending";pending=
fi
while IFS="$tab" read -r tag id encoded archs root_encoded;do
 while IFS= read -r line;do printf '%s\t%s\n' "$id" "$line";done < "$w/$id.out"
 cat "$w/$id.error" >&2
done < "$w/artifacts"
cat "$w/unused"
printf 'compat batch: %s artifacts, %s failed, %s unused declarations\n' "$observed" "$failed" "$unused" >&2
exit "$status"
