#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-check-test.sh -- one offline entry point with explicit incomplete-migration reporting.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
ROOT=.; FORMAT=text; KIND=auto; MODE=check; ID=; IMPORT=; PREPARED=; TIER=checkout; REPO_STATE=no; REPO=
while [ $# -gt 0 ]; do
  case "$1" in
    --list) MODE=list; shift ;;
    --explain) [ $# -ge 2 ] || exit 2; MODE=explain; ID=$2; shift 2 ;;
    --root|--format|--kind|--export-manifest|--sources)
      [ $# -ge 2 ] || exit 2
      case "$1" in --root) ROOT=$2 ;; --format) FORMAT=$2 ;; --kind) KIND=$2 ;; --export-manifest) IMPORT=$2 ;; --sources) PREPARED=$2; TIER=operation ;; esac
      shift 2 ;;
    --repo-state) REPO_STATE=yes; shift ;;
    --repo) [ $# -ge 2 ] && [ -n "$2" ] || { echo 'shipyard-check: --repo requires OWNER/REPO' >&2;exit 2; }; REPO=$2; shift 2 ;;
    --dist|--runtime) printf 'shipyard-check: %s requires its later-tier implementation; no proof was run\n' "$1" >&2; exit 2 ;;
    *) echo "shipyard-check: unknown option $1" >&2; exit 2 ;;
  esac
done
case "$FORMAT:$KIND" in text:auto|text:product|text:non-product|records:auto|records:product|records:non-product) ;; *) echo 'shipyard-check: invalid format or kind' >&2; exit 2 ;; esac
if [ "$REPO_STATE" = yes ];then
 [ "$MODE:$TIER" = check:checkout ] && [ -z "$IMPORT$PREPARED" ] || exit 2
 ROOT=$(CDPATH='' cd "$ROOT" && pwd -P)
 evidence_root=$ROOT
 . "$SELF/policy/test-evidence-library.sh"
 evidence_prepare_path || exit 2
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
if [ "$REPO_STATE" = yes ];then
 status=0
 sh "$SELF/policy/fleet-bridge.sh" --root "$ROOT" --repo "$REPO" --out "$w/report" || status=$?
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
