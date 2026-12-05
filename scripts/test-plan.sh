#!/bin/sh
# platform: host-agnostic
# spec: tests/test-plan-test.sh -- plan complete observations by capability and preserve every unsupported or later prerequisite.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
ROOT=.; SNAPSHOT=; TIER=checkout; HOST=; OUT=; CTEST_JSON=; ARTIFACTS=; PREPARED=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --root) ROOT=$2 ;; --snapshot) SNAPSHOT=$2 ;; --tier) TIER=$2 ;; --host) HOST=$2 ;; --out) OUT=$2 ;; --ctest-json) CTEST_JSON=$2 ;; --artifacts) ARTIFACTS=$2 ;; --prepared) PREPARED=$2 ;; *) exit 2 ;; esac; shift 2
done
case "$TIER" in checkout|source|artifact|runtime) ;; *) exit 2 ;; esac
case "$HOST" in Linux/x86_64|Linux/arm64|Darwin/x86_64|Darwin/arm64) ;; *) exit 2 ;; esac
[ -d "$ROOT" ] && [ -r "$SNAPSHOT" ] && [ -n "$OUT" ] && [ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2
ROOT="$(CDPATH='' cd "$ROOT" && pwd -P)"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan.XXXXXX")"; pending=; finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
sh "$SELF/policy/format.sh" validate "$SNAPSHOT" || exit 2
cp "$SNAPSHOT" "$w/snapshot" || exit 2
hash_file() { shasum -a 256 < "$1" > "$w/hash" || exit 2; read -r digest rest < "$w/hash" || exit 2; [ "${#digest}" = 64 ] || exit 2; printf '%s\n' "$digest"; }
policy_code=$(sh "$SELF/policy/code-digest.sh") || exit 2
helper_tree=$(sh "$SELF/policy/helper-digest.sh") || exit 2
copy_input() {
  encoded=$1; destination=$2
  path="$(printf '%s' "$encoded" | sh "$SELF/policy/format.sh" decode)" || exit 2
  case "$path" in ''|/*|.|..|../*|*/../*|*/..|./*|*/./*|*//*) exit 2 ;; esac
  expected="$(awk -F '\t' -v p="$encoded" '$1=="subject" && $2==p && $3=="file" {print $5}' "$w/snapshot")"
  [ -n "$expected" ] && [ -f "$ROOT/$path" ] && [ ! -L "$ROOT/$path" ] || exit 2
  LC_ALL=C tr -d '\000' < "$ROOT/$path" > "$destination" || exit 2
  cmp -s "$ROOT/$path" "$destination" || exit 2
  [ "$(hash_file "$destination")" = "$expected" ] || exit 2
}
copy_input test-plan.tsv "$w/declarations"
if [ -e "$ROOT/test-capability-decisions.tsv" ] || [ -L "$ROOT/test-capability-decisions.tsv" ]; then
  copy_input test-capability-decisions.tsv "$w/decisions"
else : > "$w/decisions"; fi
: > "$w/exemptions";exemptions_hash=-
if [ -e "$ROOT/test-exemptions.tsv" ] || [ -L "$ROOT/test-exemptions.tsv" ]; then
  copy_input test-exemptions.tsv "$w/exemptions"
  exemptions_hash="$(hash_file "$w/exemptions")"
fi
source_context_hash="$(sh "$SELF/policy/test-context-digest.sh" "$w/snapshot")" || exit 2
awk -F '\t' '$1=="subject" && $2 ~ /^tests\/[^\/]+[.](sh|bats|bash)$/ {print $2}' "$w/snapshot" > "$w/discovered" || exit 2
awk -F '\t' '$0 !~ /^#/ && NF==6 {print $5}' "$w/declarations" > "$w/declared-entries" || exit 2
cat "$w/discovered" "$w/declared-entries" > "$w/all-entries" || exit 2
LC_ALL=C sort -u "$w/all-entries" > "$w/entries" || exit 2
: > "$w/ctest"
ctest_hash=-;ctest_executables_hash=-
if [ -n "$CTEST_JSON" ]; then
  sh "$SELF/policy/ctest-inputs.sh" "$CTEST_JSON" "$w/ctest-inputs" || exit 2
  cp "$w/ctest-inputs/availability" "$w/ctest"
  ctest_hash=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/ctest-inputs/model")
  ctest_executables_hash=$(hash_file "$w/ctest-inputs/executables") || exit 2
fi

: > "$w/headers"
while IFS= read -r entry; do
  [ -n "$entry" ] || continue
  copy_input "$entry" "$w/entry"
  case "$entry" in
    CMakeLists.txt|*/CMakeLists.txt|*.cmake) declared_host=structured-build ;;
    *) rc=0; sh "$SELF/host-of.sh" "$w/entry" > "$w/host" || rc=$?
       declared_host=unsupported; [ "$rc" != 0 ] || declared_host="$(cat "$w/host")" ;;
  esac
  printf '%s\t%s\n' "$entry" "$declared_host" >> "$w/headers"
done < "$w/entries"
awk -F '\t' '$0 !~ /^#/ && NF==6 && $6!="-" {print $6}' "$w/declarations" > "$w/all-args" || exit 2
LC_ALL=C sort -u "$w/all-args" > "$w/args-files" || exit 2
while IFS= read -r args_file; do
  [ -n "$args_file" ] || continue
  copy_input "$args_file" "$w/args"
  arg=
  while IFS= read -r arg || [ -n "$arg" ]; do
    printf '%s' "$arg" | sh "$SELF/policy/format.sh" decode > "$w/decoded-arg" || exit 2
  done < "$w/args"
done < "$w/args-files"
snapshot_hash="$(hash_file "$w/snapshot")"
: > "$w/artifacts";artifact_bindings_hash=-
if [ -n "$ARTIFACTS" ]; then
  sh "$SELF/policy/artifact-bindings.sh" "$ARTIFACTS" "$snapshot_hash" "$w/artifact-facts" || exit 2
  cp "$w/artifact-facts" "$w/artifacts" || exit 2
  artifact_bindings_hash="$(hash_file "$ARTIFACTS")"
fi
: > "$w/sources";prepared_manifest_hash=-
if [ -n "$PREPARED" ]; then
  for rule in source-inputs-verified source-provenance-complete; do
    sh "$SELF/policy/rules/sources.sh" "$rule" --root "$ROOT" --snapshot "$w/snapshot" --prepared "$PREPARED" > "$w/source-verification" || exit 2
    sh "$SELF/policy/format.sh" validate "$w/source-verification" || exit 2
    awk -F '\t' '$1=="result" {n++;if($3!="pass")bad=1} END {exit bad || n!=1}' "$w/source-verification" || exit 2
  done
  awk -F '\t' '$1=="source" {print $2 "\t" $5}' "$PREPARED/.shipyard-sources.tsv" > "$w/sources" || exit 2
  prepared_manifest_hash="$(hash_file "$PREPARED/.shipyard-sources.tsv")"
fi
: > "$w/targets"
if [ -e "$ROOT/test-target.tsv" ] || [ -L "$ROOT/test-target.tsv" ]; then
  copy_input test-target.tsv "$w/target-input"
  awk -F '\t' '$0 !~ /^#/ && NF {if(NF!=3 || $1!="target" || $2 !~ /^(Linux|Darwin)\/(x86_64|arm64)$/ || seen[$2]++ || ($3!="-" && $3 !~ /^[0-9]+([.][0-9]+)*$/))bad=1;print $2 "\t" $3} END {exit bad ? 2 : 0}' "$w/target-input" > "$w/targets" || exit 2
fi
native_ready=0;darwin_ready=0;native_gap_known=0;darwin_gap_known=0
actual_os=-;actual_version=-;actual_kernel=-;actual_process=-;actual_hardware=-
if [ "$TIER" = runtime ]; then
  actual_os="$(uname -s)" || exit 2
  actual_process="$(uname -m)" || exit 2
  actual_kernel="$(uname -r)" || exit 2
  [ -n "$actual_kernel" ] && [ "$actual_kernel" != - ] || exit 2
  actual_hardware=$actual_process;actual_version=-
  case "$actual_os" in
    Darwin)
      actual_hardware="$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$SELF/lib/host-arch.sh"; mavergreen_host_arch)" || exit 2
      # platform: guarded macOS-only call -- actual Darwin branch
      actual_version="$(sw_vers -productVersion)" || exit 2 ;;
    Linux) actual_version=$actual_kernel;case "$actual_hardware" in aarch64) actual_hardware=arm64;actual_process=arm64 ;; esac ;;
  esac
  if [ "$actual_os/$actual_hardware" = "$HOST" ] && [ "$actual_process" = "$actual_hardware" ]; then
    if [ "$actual_os" = Darwin ]; then darwin_ready=1; else darwin_gap_known=1; fi
    target_count=0;matched_target=0
    . "$SELF/lib/vercmp.sh"
    tab="$(printf '\t')"
    while IFS="$tab" read -r target minimum; do
      target_count=$((target_count+1))
      [ "$target" = "$HOST" ] || continue
      matched_target=1
      if [ "$actual_os" = Linux ] && [ "$minimum" = - ]; then native_ready=1
      elif [ "$actual_os" = Darwin ] && [ "$minimum" != - ]; then
        comparison="$(mavergreen_vercmp "$actual_version" "$minimum")" || exit 2
        case "$comparison" in 0|1) native_ready=1 ;; -1) native_gap_known=1 ;; esac
      fi
    done < "$w/targets"
    if [ "$target_count" != 0 ] && [ "$matched_target" = 0 ]; then native_gap_known=1; fi
  fi
fi
# spec: tests/policy-release-runtime-host-test.sh -- selecting a tracked Intel release leaves its guest execution to actual Mavericks.
mavericks_release_deferred=0
if [ "$TIER" = runtime ] &&
   awk -F '\t' '$1=="subject" && $2=="release-artifacts.tsv" && $7=="tracked" {found=1} END{exit !found}' "$w/snapshot" &&
   awk -F '\t' '$1=="Darwin/x86_64" && $2~/^10[.]9([.][0-9]+)?$/ {found=1} END{exit !(NR==1 && found)}' "$w/targets";then
 mavericks_status=0
 sh "$SELF/policy/mavericks-runtime-host.sh" "$actual_os" "$actual_version" "$actual_kernel" "$actual_process" "$actual_hardware" || mavericks_status=$?
 case "$mavericks_status" in 0);;1)mavericks_release_deferred=1;;*)exit 2;;esac
fi
macho_ready=0;plist_ready=0;package_ready=0
if command -v stevedore > /dev/null 2>&1; then package_ready=1;fi
for reader_kind in plist macho;do
 if awk -F '\t' -v capability="$reader_kind-reader" '
  $0!~/^#/ && NF==6 && index("," $3 ",","," capability ",") {needed=1}
  END{exit !needed}
 ' "$w/declarations" &&
    /bin/sh "$SELF/policy/test-reader-binding.sh" "$reader_kind" "$ROOT" "$PREPARED" > "$w/$reader_kind-reader";then
  case "$reader_kind" in plist)plist_ready=1;;macho)macho_ready=1;;esac
 fi
done
bats_ready=0; command -v bats > /dev/null 2>&1 && bats_ready=1
printf 'schema\tshipyard-test-plan/v1\nidentity\thost\t%s\nidentity\ttier\t%s\nidentity\tsource-snapshot-sha256\t%s\nidentity\tcapabilities-sha256\t%s\n' "$HOST" "$TIER" "$(hash_file "$w/snapshot")" "$(hash_file "$SELF/policy/capabilities.tsv")" > "$w/report"
printf 'identity\tctest-json-sha256\t%s\nidentity\tartifact-bindings-sha256\t%s\nidentity\tprepared-manifest-sha256\t%s\n' "$ctest_hash" "$artifact_bindings_hash" "$prepared_manifest_hash" >> "$w/report"
printf 'identity\tctest-executables-sha256\t%s\n' "$ctest_executables_hash" >> "$w/report"
# spec: tests/test-evidence-host-test.sh -- exact fresh replanning invalidates observations after a host context change.
for runtime_field in os os-version kernel process-arch hardware-arch;do
  case "$runtime_field" in
    os)value=$actual_os;;os-version)value=$actual_version;;kernel)value=$actual_kernel;;
    process-arch)value=$actual_process;;hardware-arch)value=$actual_hardware;;
  esac
  encoded_value=$value
  if [ "$TIER" = runtime ];then
    encoded_value=$(printf '%s' "$value" | sh "$SELF/policy/format.sh" encode) || exit 2
  fi
  printf 'identity\truntime-%s\t%s\n' "$runtime_field" "$encoded_value" >> "$w/report"
done
printf 'identity\texemptions-sha256\t%s\nidentity\tsource-context-sha256\t%s\n' "$exemptions_hash" "$source_context_hash" >> "$w/report"
printf 'identity\tpolicy-code-sha256\t%s\nidentity\thelper-tree-sha256\t%s\n' "$policy_code" "$helper_tree" >> "$w/report"
status=0
LC_ALL=C awk -F '\t' -v tier="$TIER" -v host="$HOST" -v bats="$bats_ready" -v configured="${CTEST_JSON:+yes}" -v native="$native_ready" -v mavericks_release_deferred="$mavericks_release_deferred" -v darwin="$darwin_ready" -v macho="$macho_ready" -v plist="$plist_ready" -v package_reader="$package_ready" -v native_gap="$native_gap_known" -v darwin_gap="$darwin_gap_known" -v context="$source_context_hash" '
  function field(s,t) {t=s; gsub(/%25|%09|%0A|%0D/,"",t); return t !~ /%|[\r\001-\010\013\014\016-\037]/}
  function blocked(s) {verdict="blocked"; reason=s}
  function canonical(s, a,n,i,j,t,out) {n=split(s,a,","); for(i=1;i<=n;i++)for(j=i+1;j<=n;j++)if(a[j]<a[i]) {t=a[i];a[i]=a[j];a[j]=t}; out=a[1]; for(i=2;i<=n;i++)out=out "," a[i]; return out}
  BEGIN {OFS="\t"; rank["checkout"]=0;rank["source"]=1;rank["artifact"]=2;rank["runtime"]=3}
  FILENAME==ARGV[1] {if($0 !~ /^#/ && NF==4) {cap_tier[$1]=$2;cap_owner[$1]=$4};next}
  FILENAME==ARGV[2] {if($1=="subject") {kinds[$2]=$3;hashes[$2]=$5};next}
  FILENAME==ARGV[3] {
    if($0 !~ /^#/ && NF) {
      if(NF!=5 || decision[$1]++)bad_decisions=1
      decision_hash[$1]=$2;decision_caps[$1]=canonical($3);decision_reason[$1]=$4;decision_evidence[$1]=$5
    };next
  }
  FILENAME==ARGV[4] {headers[$1]=$2;next}
  FILENAME==ARGV[5] {discovered[$0]=1;next}
  FILENAME==ARGV[6] {ctest[$1]=$2;next}
  FILENAME==ARGV[7] {artifact_hash[$1]=$2;next}
  FILENAME==ARGV[8] {source_hash[$1]=$2;next}
  FILENAME==ARGV[9] {
    if($0 !~ /^#/ && NF) {
      if(NF!=9 || ex_seen[$1]++)bad_exemptions=1
      for(i=1;i<=NF;i++)if(!field($i) || $i=="" || $i=="-")bad_exemptions=1
      if(length($2)!=64 || $2 ~ /[^a-f0-9]/ || length($3)!=64 || $3 ~ /[^a-f0-9]/ || $4 !~ /^(Linux|Darwin)\/(x86_64|arm64)$/ || $9 !~ /^[a-z][a-z0-9-]*$/)bad_exemptions=1
      ex_entry[$1]=$2;ex_context[$1]=$3;ex_host[$1]=$4;ex_reason[$1]=$5;ex_evidence[$1]=$6;ex_revisit[$1]=$7;ex_destination[$1]=$8;ex_task[$1]=$9
    };next
  }
  /^#/ || NF==0 {next}
  {
    verdict="selected";reason="eligible by declared capabilities; execution proof remains required";owner="-";input_hash="-";args_hash="-"
    if(NF!=6) {print "issue","blocked","malformed test declaration";issues++;code=2;next}
    suite=$1;property=$2;caps=$3;input=$4;entry=$5;args=$6;covered[entry]=1
    for(i=1;i<=NF;i++)if(!field($i) || $i=="")blocked("malformed encoded test field")
    if((suite !~ /^[a-z][a-z0-9-]*$/ && suite !~ /^ctest:[0-9]+:.+$/) || suites[suite]++)blocked("invalid or duplicate suite identity")
    if(kinds[entry]!="file" || headers[entry]=="unsupported" || !(entry in headers))blocked("suite is not a readable declared-host snapshot file")
    if(suite ~ /^ctest:/) {
      if(!configured || !(suite in ctest) || headers[entry]!="structured-build")blocked("configured CTest observation is unavailable or mismatched")
      else {covered_ctest[suite]=1;if(ctest[suite]=="disabled")blocked("configured CTest observation is disabled")}
    } else if(headers[entry]=="structured-build")blocked("build metadata is not a shell suite entry")
    if(bad_decisions)blocked("malformed host replacement record")
    if(headers[entry]=="macOS-only") {
      if(decision[entry]!=1 || decision_hash[entry]!=hashes[entry] || decision_caps[entry]!=canonical(caps) || decision_reason[entry]=="" || kinds[decision_evidence[entry]]!="file")blocked("broad host label needs a current capability replacement record")
    }
    n=split(caps,c,",");highest=0;unknown=0
    for(k in seen_caps)delete seen_caps[k]
    for(i=1;i<=n;i++) {
      if(!(c[i] in cap_tier) || seen_caps[c[i]]++) {blocked("unknown or repeated capability");unknown=1;continue}
      r=rank[cap_tier[c[i]]];if(r>highest) {highest=r;owner=cap_owner[c[i]]}
    }
    if(verdict=="selected" && highest>rank[tier]) {verdict="deferred";reason="later capability proof is required"}
    if(verdict=="selected" && mavericks_release_deferred && seen_caps["native-target"]) {
      if(input !~ /^artifact:/)blocked("native target execution must bind a release artifact")
      else {verdict="deferred";reason="shipped Intel program execution requires native Mavericks"}
    }

    if(index(input,"fixture:")==1) {
      p=substr(input,9)
      if(kinds[p]=="file")input_hash=hashes[p]
      else blocked("fixture input is not a snapshot file")
    } else if(input ~ /^artifact:[a-z][a-z0-9-]*$/) {p=substr(input,10);if(p in artifact_hash)input_hash=artifact_hash[p]}
    else if(input ~ /^source:[a-z][a-z0-9-]*$/) {p=substr(input,8);if(p in source_hash)input_hash=source_hash[p]}
    else blocked("unknown input binding")
    if(args!="-") {
      if(kinds[args]!="file")blocked("argument file is not a snapshot file")
      else args_hash=hashes[args]
    }
    if(verdict=="selected" && input_hash=="-")blocked("bound prepared source or built artifact context is required")
    if(verdict=="selected" && suite ~ /^ctest:/ && ctest[suite]!="ready")blocked("configured CTest command must be built and available")
    if(verdict=="selected" && entry ~ /[.]bats$/ && !bats)blocked("Bats is required; absence is not passing evidence")
    eligible_before_host=(verdict=="selected");host_scoped=1;known_gap=0
    if(verdict=="selected") {
      for(i=1;i<=n;i++) {
        if(c[i]!="native-target" && c[i]!="darwin-services")host_scoped=0
        if(c[i]=="native-target" && !native) {if(native_gap)known_gap=1;else host_scoped=0}
        if(c[i]=="darwin-services" && !darwin) {if(darwin_gap)known_gap=1;else host_scoped=0}
        if(c[i]=="native-target" && (!native || input !~ /^artifact:/))blocked("actual native target host and product floor are required; no Rosetta trial")
        if(c[i]=="darwin-services" && !darwin)blocked("actual native Darwin service host is required")
        if(c[i]=="macho-reader") {
          if(suite~/^ctest:/ || entry!~/[.](sh|bats|bash)$/)blocked("portable Mach-O reading requires a shell suite")
          else if(!macho)blocked("both portable native Mach-O readers are required")
        }
        if(c[i]=="plist-reader") {
          if(suite~/^ctest:/ || entry!~/[.](sh|bats|bash)$/)blocked("portable plist reading requires a shell suite")
          else if(!plist)blocked("portable native plist reader is required")
        }
        if(c[i]=="package-reader" && !package_reader)blocked("portable native package reader is required")
        if(c[i]=="gui" || c[i]=="hardware")blocked("named actual observation provider is required")
        if(c[i]=="artifact" && input !~ /^artifact:/)blocked("artifact observations must bind built bytes")
        if(c[i]=="prepared-source" && input !~ /^source:/)blocked("source observations must bind verified prepared input")
      }
    }
    if(verdict=="selected")owner="-"
    if(bad_exemptions)blocked("malformed scoped exception record")
    if(ex_seen[suite] && ex_host[suite]==host) {
      ex_used[suite]=1
      if(ex_entry[suite]!=hashes[entry] || ex_context[suite]!=context || kinds[ex_evidence[suite]]!="file")blocked("scoped exception is stale or lacks evidence")
      else if(verdict=="blocked" && eligible_before_host && host_scoped && known_gap && !bad_exemptions) {
        verdict="exempt-with-record";owner=ex_destination[suite];reason="recorded known host gap; no test execution proof is claimed"
        print "exemption",suite,ex_entry[suite],ex_context[suite],ex_host[suite],ex_reason[suite],ex_evidence[suite],ex_revisit[suite],ex_destination[suite],ex_task[suite]
      } else if(verdict=="selected")blocked("host-gap exception must be revisited because its prerequisite is available")
    }
    observations++;counts[verdict]++
    print "observation",suite,verdict,property,caps,owner,input,entry,args,hashes[entry],args_hash,input_hash,reason
  }
  END {
    for(p in ex_seen)if(ex_host[p]==host && !ex_used[p]) {print "issue","blocked","exception names no planned suite";issues++}
    if(counts["blocked"] || issues)code=2
    for(p in discovered)if(!covered[p]) {print "coverage",p,"uncovered";missing++;if(code!=2)code=1}
    for(p in ctest)if(!covered_ctest[p]) {print "coverage",p,"uncovered";missing++;if(code!=2)code=1}
    if(!observations && !missing) {print "issue","blocked","no observations were planned";issues++;code=2}
    if(("CMakeLists.txt" in kinds) && !configured) {
      if(rank[tier]>0) {print "issue","blocked","configured CTest discovery is required";issues++;code=2}
      else {print "prerequisite","configured-ctest","deferred","configure-test-observations";prerequisites++}
    }
    print "summary",counts["selected"]+0,counts["deferred"]+prerequisites,counts["blocked"]+issues,missing+0,counts["exempt-with-record"]+0
    exit code
  }
' "$SELF/policy/capabilities.tsv" "$w/snapshot" "$w/decisions" "$w/headers" "$w/discovered" "$w/ctest" "$w/artifacts" "$w/sources" "$w/exemptions" "$w/declarations" >> "$w/report" || status=$?
for reader_kind in plist macho;do
 if awk -F '\t' -v capability="$reader_kind-reader" '
  $1=="observation" && $3=="selected" && index("," $5 ",","," capability ",") {needed=1}
  END{exit !needed}
 ' "$w/report";then
  reader_binding=$(cut -f1 "$w/$reader_kind-reader") || exit 2
  [ -n "$reader_binding" ] || exit 2
  printf 'identity\t%s-reader-sha256\t%s\n' "$reader_kind" "$reader_binding" >> "$w/report"
 fi
done
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/policy/test-plan-format.sh" "$w/report" || exit 2
[ "$policy_code" = "$(sh "$SELF/policy/code-digest.sh")" ] && [ "$helper_tree" = "$(sh "$SELF/policy/helper-digest.sh")" ] || { echo 'test-plan: trusted implementation changed during planning' >&2;exit 2; }
pending="$(mktemp "$OUT.pending.XXXXXX")" || exit 2
cp "$w/report" "$pending" || exit 2
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2
mv "$pending" "$OUT" || exit 2
pending=;finished=1
exit "$status"
