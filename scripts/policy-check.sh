#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-check-test.sh -- one offline entry point with explicit incomplete-migration reporting.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
ROOT=.; FORMAT=text; KIND=auto; MODE=check; ID=; IMPORT=; PREPARED=; TIER=checkout; REPO_STATE=no; FLEET_READY=; REPO=; DIST=; RUNTIME=; RELEASE_CONTEXT=
while [ $# -gt 0 ]; do
  case "$1" in
    --list) MODE=list; shift ;;
    --explain) [ $# -ge 2 ] || exit 2; MODE=explain; ID=$2; shift 2 ;;
    --root|--format|--kind|--export-manifest|--sources)
      [ $# -ge 2 ] || exit 2
      case "$1" in --root) ROOT=$2 ;; --format) FORMAT=$2 ;; --kind) KIND=$2 ;; --export-manifest) IMPORT=$2 ;; --sources) PREPARED=$2; TIER=operation ;; esac
      shift 2 ;;
    --repo-state) REPO_STATE=yes; shift ;;
    --fleet-configure-ready|--fleet-preflight-ready)
      [ -z "$FLEET_READY" ] || exit 2
      FLEET_READY=${1#--fleet-}; FLEET_READY=${FLEET_READY%-ready}; shift ;;
    --repo) [ $# -ge 2 ] && [ -n "$2" ] || { echo 'shipyard-check: --repo requires OWNER/REPO' >&2;exit 2; }; REPO=$2; shift 2 ;;
    --dist|--runtime|--release-context)
      [ $# -ge 2 ] && [ -n "$2" ] || exit 2
      case "$1" in
        --dist) [ -z "$DIST" ] || exit 2; DIST=$2 ;;
        --runtime) [ -z "$RUNTIME" ] || exit 2; RUNTIME=$2 ;;
        --release-context) [ -z "$RELEASE_CONTEXT" ] || exit 2; RELEASE_CONTEXT=$2 ;;
      esac
      shift 2 ;;
    *) echo "shipyard-check: unknown option $1" >&2; exit 2 ;;
  esac
done
case "$FORMAT:$KIND" in text:auto|text:product|text:non-product|records:auto|records:product|records:non-product) ;; *) echo 'shipyard-check: invalid format or kind' >&2; exit 2 ;; esac
if [ -n "$FLEET_READY" ];then
 [ "$MODE:$TIER:$REPO_STATE:$KIND" = check:checkout:no:auto ] && [ -z "$IMPORT$REPO$DIST$RUNTIME$RELEASE_CONTEXT" ] || exit 2
 exec sh "$SELF/policy/fleet-configure-ready.sh" "$ROOT" "$FORMAT" "$FLEET_READY"
fi
if [ -n "$DIST$RUNTIME" ]; then
  [ "$MODE:$TIER:$REPO_STATE" = check:checkout:no ] && [ -z "$IMPORT$REPO" ] || exit 2
  [ "$KIND" != non-product ] || { echo 'shipyard-check: artifact and runtime checks require product checkout rules' >&2;exit 2; }
  KIND=product
  ROOT=$(CDPATH='' cd "$ROOT" && pwd -P)
  if [ -d "$DIST" ];then DIST=$(CDPATH='' cd "$DIST" && pwd -P);fi
  runtime_path=$RUNTIME
  if [ -d "$RUNTIME" ];then runtime_path=$(CDPATH='' cd "$RUNTIME" && pwd -P);fi
  evidence_root=$ROOT
  . "$SELF/policy/test-evidence-library.sh"
  evidence_prepare_path "$DIST" "$runtime_path" || exit 2
elif [ -n "$RELEASE_CONTEXT" ]; then
  echo 'shipyard-check: --release-context requires --dist' >&2
  exit 2
fi
if [ "$REPO_STATE" = yes ];then
 [ "$MODE:$TIER" = check:checkout ] && [ -z "$IMPORT$PREPARED" ] || exit 2
 ROOT=$(CDPATH='' cd "$ROOT" && pwd -P)
 evidence_root=$ROOT
 . "$SELF/policy/test-evidence-library.sh"
 evidence_prepare_path || exit 2
 # spec: tests/policy-fleet-boundary-test.sh -- reject candidate-owned scratch before checkout rules or credential discovery.
 TMPDIR=$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P) || exit 2
 case "$TMPDIR/" in
  "${ROOT%/}/"*)echo 'shipyard-check: temporary workspace is candidate-owned; select a host TMPDIR' >&2;exit 2;;
 esac
 export TMPDIR
elif [ -n "$REPO" ];then exit 2
fi
sh "$SELF/policy/registry.sh" validate > /dev/null || exit 2
case "$MODE" in
 list) awk -F '\t' '$0 !~ /^#/ && NF {print $1 "\t" $8 "\t" $11}' "$SELF/policy/registry.tsv"; exit 0 ;;
 explain)
   path="$(awk -F '\t' -v id="$ID" '$1==id {print $7}' "$SELF/policy/registry.tsv")"
   [ -n "$path" ] || { echo "shipyard-check: unknown rule $ID" >&2; exit 2; }
   cat "$SELF/policy/explain/$path"; exit 0 ;;
esac
ROOT="$(CDPATH='' cd "$ROOT" && pwd -P)"
if [ "$KIND" = auto ] && { [ -f "$ROOT/INGREDIENTS.md" ] || [ -f "$ROOT/UPSTREAM_VERSION" ] || [ -f "$ROOT/.github/workflows/release.yml" ]; }; then KIND=product; fi
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-command.XXXXXX")"
trap 'st=$?; rm -rf "$w"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
remote_blocked() {
 status=2
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tfleet-configuration-audit\nidentity\texecution-authority\tnone\nresult\tfleet-configuration\tblocked\t.\t%s\t%s\nend\t3\n' "$2" "$3" > "$1"
}
if [ "$REPO_STATE" = yes ];then
 repository_ready=yes
 if full_root=$(sh "$SELF/policy/repository-root.sh" "$ROOT");then ROOT=$full_root
 else
  repository_ready=no;status=2
  remote_blocked "$w/report" "incomplete repository context" "select the complete Git repository root"
 fi
 if [ "$repository_ready" = yes ];then
 policy_code=$(sh "$SELF/policy/code-digest.sh") || exit 2
 sh "$SELF/policy/snapshot.sh" --root "$ROOT" --out "$w/checkout-snapshot" || exit 2
 status=0
 sh "$SELF/policy/evaluate.sh" --root "$ROOT" --tier checkout --prepared '' --snapshot "$w/checkout-snapshot" --report "$w/checkout" --kind "$KIND" || status=$?
 if [ "$status" = 0 ];then
  sh "$SELF/policy/fleet-bridge.sh" --root "$ROOT" --repo "$REPO" --out "$w/remote" || status=$?
  sh "$SELF/policy/format.sh" validate "$w/remote" || exit 2
  sh "$SELF/policy/snapshot.sh" --root "$ROOT" --out "$w/after-snapshot" || exit 2
  if ! cmp -s "$w/checkout-snapshot" "$w/after-snapshot" || [ "$policy_code" != "$(sh "$SELF/policy/code-digest.sh")" ];then
   remote_blocked "$w/remote" "source or policy changed between checkout and remote audit" "repeat both tiers with unchanged inputs"
  fi
  shasum -a 256 < "$w/checkout-snapshot" > "$w/snapshot-hash" || exit 2
  read -r checkout_sha rest < "$w/snapshot-hash"
  awk -F '\t' -v code="$policy_code" -v snapshot="$checkout_sha" '
   BEGIN {OFS="\t";print "schema","shipyard-policy/v1";print "identity","prerequisite","checkout";print "identity","checkout-source-sha256",snapshot;n=2}
   $1=="schema" || $1=="end" {next}
   $1=="summary" {subjects+=$4;if(FILENAME==ARGV[1]) {deferred=$10;print "identity","checkout-policy-version",$2;n++};next}
   {print;n++;if($1=="result")counts[$3]++}
   END {print "summary",code,"repo-state",subjects,counts["pass"]+0,counts["fail"]+0,counts["exempt-with-record"]+0,counts["blocked"]+0,counts["not-applicable"]+0,deferred+0;print "end",n+1}
  ' "$w/checkout" "$w/remote" > "$w/report" || exit 2
 else
  cp "$w/checkout" "$w/report"
 fi
 fi
elif [ -n "$DIST$RUNTIME" ];then
  policy_code=$(sh "$SELF/policy/code-digest.sh") || exit 2
  helper_code=$(sh "$SELF/policy/helper-digest.sh") || exit 2
  sh "$SELF/policy/snapshot.sh" --root "$ROOT" --out "$w/snapshot" || exit 2
  status=0
  sh "$SELF/policy/evaluate.sh" --root "$ROOT" --tier checkout --prepared '' --snapshot "$w/snapshot" --report "$w/checkout" --kind "$KIND" || status=$?
  cp "$w/checkout" "$w/report"
  if [ "$status" = 0 ];then
    requested_tier=artifact
    [ -z "$RUNTIME" ] || requested_tier=runtime
    sh "$SELF/policy/rules/artifact.sh" "$ROOT" "$DIST" "$RELEASE_CONTEXT" "$w/snapshot" "$w" || status=$?
    . "$SELF/lib/artifact-measurement-rules.sh"
    valid_measurement() {
      sh "$SELF/policy/format.sh" validate "$1" &&
        LC_ALL=C awk -F '\t' -v status="$2" -v tier="$3" -v measured_rules="$artifact_measurement_rules" \
          -f "$SELF/policy/observation-tier-frame.awk" "$1"
    }
    if ! valid_measurement "$w/artifact-results" "$status" artifact;then
      status=2
      printf 'result\tartifact-coherent\tblocked\tdist\tartifact evaluation did not complete\trepair the native artifact operations\n' > "$w/artifact-results"
    fi
    : > "$w/runtime-results"
    if [ -n "$RUNTIME" ] && [ "$status" = 0 ];then
      sh "$SELF/policy/rules/runtime.sh" "$ROOT" "$DIST" "$RUNTIME" "$w/snapshot" "$w" || status=$?
      if ! valid_measurement "$w/runtime-results" "$status" runtime;then
        status=2
        printf 'result\ttarget-suites\tblocked\tdist\truntime verification did not complete\tuse complete shared runner evidence\n' > "$w/runtime-results"
      fi
      if ! sh "$SELF/policy/artifact-inventory.sh" --root "$ROOT" --plan "$w/release-plan" --dist "$DIST" --expected "$w/inventory" --out "$w/after-runtime-inventory";then
        status=2
        printf 'result\tartifact-coherent\tblocked\tdist\tdistribution changed during runtime verification\trepeat with stable distribution inputs\n' > "$w/artifact-results"
        : > "$w/runtime-results"
      fi
    fi
    sh "$SELF/policy/snapshot.sh" --root "$ROOT" --out "$w/after-snapshot" || exit 2
    if ! cmp -s "$w/snapshot" "$w/after-snapshot" ||
       [ "$policy_code" != "$(sh "$SELF/policy/code-digest.sh")" ] ||
       [ "$helper_code" != "$(sh "$SELF/policy/helper-digest.sh")" ];then
      status=2
      printf 'result\tartifact-coherent\tblocked\tdist\tsource or policy changed between checkout and later checks\trepeat with stable source and policy inputs\n' > "$w/artifact-results"
      : > "$w/runtime-results"
    fi
    shasum -a 256 < "$w/snapshot" > "$w/snapshot-hash" || exit 2
    read -r checkout_sha rest < "$w/snapshot-hash"
    awk -F '\t' -v tier="$requested_tier" -v code="$policy_code" -v snapshot="$checkout_sha" '
      BEGIN {
        OFS="\t";print "schema","shipyard-policy/v1"
        print "identity","prerequisite","checkout"
        print "identity","checkout-source-sha256",snapshot
        print "identity","policy-code-sha256",code
        print "identity","execution-authority","none"
        n=4
      }
      $1=="schema" || $1=="end" {next}
      $1=="summary" {version=$2;subjects=$4;deferred=$10;next}
      {print;n++;if($1=="result")counts[$3]++}
      END {
        print "summary",version,tier,subjects,counts["pass"]+0,counts["fail"]+0,counts["exempt-with-record"]+0,counts["blocked"]+0,counts["not-applicable"]+0,deferred
        print "end",n+1
      }
    ' "$w/checkout" "$w/artifact-results" "$w/runtime-results" > "$w/report" || exit 2
  fi
else
set -- --root "$ROOT" --out "$w/snapshot"
[ -z "$IMPORT" ] || set -- "$@" --export-manifest "$IMPORT"
sh "$SELF/policy/snapshot.sh" "$@" || exit 2
status=0
sh "$SELF/policy/evaluate.sh" --root "$ROOT" --tier "$TIER" --prepared "$PREPARED" --snapshot "$w/snapshot" --report "$w/report" --kind "$KIND" || status=$?
fi
[ -s "$w/report" ] || { echo 'shipyard-check: evaluator produced no evidence' >&2; exit 2; }
sh "$SELF/policy/format.sh" validate "$w/report" || exit 2
if [ "$FORMAT" = records ]; then cat "$w/report"
else
  awk -F '\t' '
    $1=="identity" && $2=="principal" {account=$3}
    $1=="identity" && $2=="principal-id" {account_id=$3}
    $1=="identity" && $2=="credential-kind" {print "shipyard-check: account " account " (id " account_id "; credential type " $3 ")"}
    $1=="identity" && $2=="artifact-subject-count" {print "shipyard-check: measured " $3 " final distribution subjects"}
    $1=="identity" && $2=="runtime-host" {print "shipyard-check: verified caller-trusted runner evidence for " $3}
    $1=="result" && $3 !~ /^(pass|not-applicable)$/ {
      print $2 ": " $3 " at " $4 ": " $5; print "  fix: " $6; print "  more: shipyard-check --explain " $2
    }
    $1=="summary" {
      print "shipyard-check: policy " $2 "; " $3 " subjects " $4
      if($6==0 && $8==0) print "shipyard-check: " $3 " slice passed"
      else print "shipyard-check: " $3 " slice failed or blocked"
      print "shipyard-check: " $10 " rule contracts deferred; existing gates remain required (--list for coverage)"
    }
  ' "$w/report"
fi
finished=1
exit "$status"
