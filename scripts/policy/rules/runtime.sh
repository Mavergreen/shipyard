#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-runtime-tier-test.sh -- verify the supported single native target's complete release program set from shared runner evidence.
set -eu
[ $# = 5 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
ROOT=$1; DIST=$2; EVIDENCE=$3; SNAPSHOT=$4; WORK=$5
RESULTS=$WORK/runtime-results
printf 'schema\tshipyard-policy/v1\n' > "$RESULTS"
result() {
 printf 'result\ttarget-suites\t%s\tdist\t%s\t%s\n' "$@" >> "$RESULTS"
}
finish() {
 count=$(awk 'END{print NR-1}' "$RESULTS") || exit 2
 printf 'end\t%s\n' "$count" >> "$RESULTS"
 exit "$1"
}
blocked() { result blocked "$1" "$2"; finish 2; }
sh "$SELF/regular-output-tree.sh" "$EVIDENCE" ||
 blocked 'the runtime evidence directory is unavailable or unsafe' 'supply the shared runner evidence from the trusted execution host'
EVIDENCE=$(CDPATH='' cd "$EVIDENCE" && pwd -P) || exit 2
case "$EVIDENCE/" in
 "$ROOT/"*|"$DIST/"*) blocked 'runtime evidence belongs to the candidate source or distribution' 'supply the independent shared runner output directory';;
esac
sh "$SELF/snapshot.sh" --tree --root "$EVIDENCE" --out "$WORK/runtime-evidence-before" || exit 2
mkdir "$WORK/runtime-evidence"
cp -pR "$EVIDENCE/." "$WORK/runtime-evidence/" || exit 2
sh "$SELF/regular-output-tree.sh" "$WORK/runtime-evidence" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$WORK/runtime-evidence" --out "$WORK/runtime-evidence-copy" || exit 2
cmp -s "$WORK/runtime-evidence-before" "$WORK/runtime-evidence-copy" ||
 blocked 'runtime evidence changed while preparing verification' 'repeat with stable evidence'
frozen=$WORK/runtime-evidence
plan=$frozen/plan.tsv
[ -f "$plan" ] && [ -f "$frozen/artifact-bindings.tsv" ] &&
 sh "$SELF/test-plan-format.sh" "$plan" ||
 blocked 'runtime plan or bound artifact evidence is missing or incomplete' 'supply the complete output of run-repo-tests.sh --plan'
sh "$SELF/freeze-input.sh" "$ROOT" "$SNAPSHOT" test-target.tsv "$WORK/runtime-targets" ||
 blocked 'source-bound runtime target declarations are unavailable' 'supply a tracked test-target.tsv'
if ! target=$(LC_ALL=C awk -F '\t' '
  /^#/ || NF==0 {next}
  {n++;if(NF!=3 || $1!="target" || $2!~/^Darwin\/(x86_64|arm64)$/ || $3!~/^[0-9]+([.][0-9]+)*$/)bad=1;target=$2}
  END {if(n!=1 || bad)exit 2;print target}
' "$WORK/runtime-targets");then
 blocked 'public runtime verification needs one declared native Darwin target' 'retain separate evidence for multiple or unsupported release targets'
fi
arch=${target#Darwin/}
if ! LC_ALL=C awk -F '\t' -v target="$target" -v arch="$arch" '
  FILENAME==ARGV[1] {
    if($1=="artifact") {if($3!="program" || $5!=arch)bad=1;roles[$2]=$7;n++}
    next
  }
  $1=="identity" {identity[$2]=$3}
  $1=="summary" && ($2<1 || $3 || $4 || $5 || $6) {bad=1}
  $1=="observation" {
    if($3!="selected" || $5!~/^(portable-files|artifact|native-target)(,(portable-files|artifact|native-target))*$/)bad=1
    if($5~/(^|,)native-target(,|$)/) {
      role=substr($7,10)
      if($7!~/^artifact:/ || !(role in roles) || $12!=roles[role])bad=1
      measured[role]=1
    }
  }
  END {
    for(role in roles)if(!(role in measured))bad=1
    exit (bad || !n || identity["tier"]!="runtime" || identity["host"]!=target ||
          identity["runtime-os"]!="Darwin" || identity["runtime-process-arch"]!=arch ||
          identity["runtime-hardware-arch"]!=arch || identity["prepared-manifest-sha256"]!="-" ||
          identity["ctest-json-sha256"]!="-") ? 2 : 0
  }
' "$WORK/inventory" "$plan";then
 blocked 'runner plan does not cover the complete supported native release subjects' 'supply one current native observation plan covering every declared raw program and target'
fi
# spec: tests/policy-release-runtime-host-test.sh -- the raw program receipt must come from Intel Mavericks for the family's x86_64 target.
if [ "$arch" = x86_64 ];then
 LC_ALL=C awk -F '\t' '
  $1=="identity" && $2=="runtime-os-version" {version=$3}
  $1=="identity" && $2=="runtime-kernel" {kernel=$3}
  END {printf "%s\t%s\n",version,kernel}
 ' "$plan" > "$WORK/requested-runtime-host"
 IFS="$(printf '\t')" read -r version kernel < "$WORK/requested-runtime-host"
 sh "$SELF/mavericks-runtime-host.sh" Darwin "$version" "$kernel" "$arch" "$arch" ||
  blocked 'Intel release runtime evidence must come from native Mavericks' 'produce the required release observations on Mac OS X 10.9'
fi
if ! LC_ALL=C awk -F '\t' '
  BEGIN {OFS="\t"}
  FILENAME==ARGV[1] {if($1=="artifact") {paths[$2]=$4;digests[$2]=$7};next}
  $1=="artifact" {
    if(NF!=4 || !($2 in paths) || seen[$2]++ || $4!=digests[$2])bad=1
    print paths[$2],$3
  }
  END {for(role in paths)if(seen[role]!=1)bad=1;exit bad ? 2 : 0}
' "$WORK/inventory" "$frozen/artifact-bindings.tsv" > "$WORK/runtime-paths";then
 blocked 'runner artifact roles or bytes differ from the final distribution' 'bind the shipped files under their declared release roles before executing the runtime plan'
fi
tab=$(printf '\t')
while IFS="$tab" read -r asset encoded_path;do
 bound=$(printf '%s' "$encoded_path" | sh "$SELF/format.sh" decode) || exit 2
 case "$bound" in /*);;*)exit 2;;esac
 parent=$(CDPATH='' cd "$(dirname "$bound")" && pwd -P) || exit 2
 [ "$parent/$(basename "$bound")" = "$DIST/$asset" ] ||
  blocked 'runner artifact paths differ from the final distribution' 'bind the shipped files from the supplied distribution before executing the runtime plan'
done < "$WORK/runtime-paths"

# spec: tests/policy-runtime-tier-test.sh -- verify the caller-trusted run's bindings and process results without invoking a suite.
status=0
sh "$SELF/../test-evidence.sh" verify --root "$ROOT" --plan "$plan" --evidence "$frozen" \
 --dist "$DIST" --out "$WORK/runtime-verification" || status=$?
case "$status" in
 0) verdict=pass;;
 1) verdict=fail;;
 *) blocked 'shared test evidence did not verify' 'regenerate complete runner evidence on the required native host';;
esac
inv_dist=$(awk -F '\t' '$1=="identity" && $2=="dist-content-sha256" {print $3}' "$WORK/inventory")
inv_source=$(awk -F '\t' '$1=="identity" && $2=="source-snapshot-sha256" {print $3}' "$WORK/inventory")
if ! sh "$SELF/format.sh" validate "$WORK/runtime-verification" ||
 ! LC_ALL=C awk -F '\t' -v dist="$inv_dist" -v source="$inv_source" -v verdict="$verdict" '
  $1=="identity" {if(keys[$2]++)bad=1;identity[$2]=$3}
  $1=="result" {
   if($4!="selected-observations")bad=1
   if($2=="test-evidence-complete") {if($3!=verdict)bad=1;execution++}
   else if($2~/^(bats-required|crash-not-pass)$/) {
    if($3!~/^(pass|fail|not-applicable)$/ || (verdict=="pass" && $3=="fail"))bad=1
    measured[$2]++
   }
   else bad=1
  }
  END {
    exit (bad || execution!=1 || measured["bats-required"]!=1 || measured["crash-not-pass"]!=1 || identity["scope"]!="verified-test-evidence" ||
          identity["dist-tree-sha256"]!=dist || identity["source-snapshot-sha256"]!=source ||
          identity["execution-authority"]!="none") ? 2 : 0
  }
 ' "$WORK/runtime-verification";then
 blocked 'verified runtime receipt does not match the measured release distribution' 'repeat both tiers with identical source and distribution inputs'
fi
sh "$SELF/regular-output-tree.sh" "$EVIDENCE" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$EVIDENCE" --out "$WORK/runtime-evidence-after" || exit 2
cmp -s "$WORK/runtime-evidence-before" "$WORK/runtime-evidence-after" ||
 blocked 'runtime evidence changed during verification' 'repeat with stable evidence'
if [ "$status" = 0 ];then
 result pass 'complete shared-runner evidence verified for the declared native programs and target' '-'
else
 result fail 'verified shared runner evidence records a failed required observation' 'repair the failing runtime tests and produce new evidence'
fi
if [ "$arch" = x86_64 ];then
 printf 'result\ttarget-runtime-host\tpass\tdist\truntime observations used native Intel Mavericks\t-\n' >> "$RESULTS"
else
 printf 'result\ttarget-runtime-host\tnot-applicable\tdist\tthis receipt selects a different runtime target\t-\n' >> "$RESULTS"
fi
# spec: tests/policy-runtime-tier-test.sh -- read exit 77 only from selected native results after validating the evidence and logs.
LC_ALL=C awk -F '\t' '
 FILENAME==ARGV[1] {
  if($1=="observation" && $3=="selected" && $5~/(^|,)native-target(,|$)/)required[$2]=1
  next
 }
 $1=="observation" && ($2 in required) {tested++;if($4==77)skipped++}
 END {
  if(tested<1)exit 2
  if(skipped)printf "result\ttarget-no-skip\tfail\tdist\t%d required native suite(s) exited 77\trerun each required guest suite to completion\n",skipped
  else printf "result\ttarget-no-skip\tpass\tdist\t%d required native suite(s) completed without exit 77\t-\n",tested
 }
' "$plan" "$frozen/results.tsv" >> "$RESULTS" || exit 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="result" && $2~/^(bats-required|crash-not-pass)$/ {$4="dist";print}' "$WORK/runtime-verification" >> "$RESULTS"
printf 'identity\truntime-evidence-trust\tcaller-trusted-shared-runner\n' >> "$RESULTS"
awk -F '\t' '$1=="identity" && $2~/^(host|plan-sha256|evidence-stream-sha256|runtime-os-version|runtime-kernel|runtime-process-arch|runtime-hardware-arch)$/ {if($2!~/^runtime-/)$2="runtime-" $2;OFS="\t";print $1,$2,$3}' "$WORK/runtime-verification" >> "$RESULTS"
finish "$status"
