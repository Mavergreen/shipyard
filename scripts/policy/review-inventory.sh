#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-inventory-review-test.sh -- acceptance requires a current review record for every source unit, separately from structural validation.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
LEDGER=; REVIEWS=; EVIDENCE_ROOT=.; SOURCE=; REGISTRY="$SELF/registry.tsv"
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --ledger) LEDGER=$2 ;; --reviews) REVIEWS=$2 ;; --evidence-root) EVIDENCE_ROOT=$2 ;; --source) SOURCE=$2 ;; --registry) REGISTRY=$2 ;; *) exit 2 ;; esac
  shift 2
done
[ -r "$LEDGER" ] && [ -r "$REVIEWS" ] && [ -r "$SOURCE" ] && [ -d "$EVIDENCE_ROOT" ] || exit 2
sh "$SELF/registry.sh" validate --registry "$REGISTRY" --ledger "$LEDGER" --source "$SOURCE" > /dev/null || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/inventory-review.XXXXXX")"; trap 'rm -rf "$w"' EXIT
tab="$(printf '\t')"
: > "$w/mappings"
while IFS= read -r row; do
  case "$row" in ''|\#*) continue ;; esac
  key=${row%%"$tab"*}; rest=${row#*"$tab"}; source_digest=${rest%%"$tab"*}
  printf '%s\n' "$row" > "$w/row"
  shasum -a 256 "$w/row" > "$w/hash" || exit 2
  read -r mapping_digest remainder < "$w/hash"
  printf '%s\t%s\t%s\n' "$key" "$source_digest" "$mapping_digest" >> "$w/mappings"
done < "$LEDGER"
awk -F '\t' '
  /^[[:space:]]*#/ || NF==0 {next}
  FILENAME==ARGV[1] {
    if(NF!=3 || source[$1]++) bad=1
    digest[$1]=$2; mapping[$1]=$3; next
  }
  {
    if(NF!=5 || seen[$1]++ || !source[$1] || digest[$1]!=$2 || mapping[$1]!=$3) {bad=1; next}
    if($4=="pending") pending++
    else if($4=="rejected") {rejected++; if($5=="-")bad=1}
    else if($4=="accepted") {accepted++; if($5=="-")bad=1}
    else bad=1
    if($4!="pending") print $5
  }
  END {
    for(k in source) {total++; if(!seen[k])bad=1}
    if(!total)bad=1
    printf "inventory-review: %d accepted, %d pending, %d rejected; structural coverage is a separate prerequisite\n", accepted,pending,rejected > "/dev/stderr"
    exit (bad || pending) ? 2 : (rejected ? 1 : 0)
  }
' "$w/mappings" "$REVIEWS" > "$w/evidence" 2> "$w/summary" && status=0 || status=$?
cat "$w/summary"
while IFS= read -r evidence; do
  case "$evidence" in ''|-|/*|..|../*|*/../*|*/..|./*|*/./*|*//*) echo 'inventory-review: unsafe evidence reference' >&2; exit 2 ;; esac
  [ -s "$EVIDENCE_ROOT/$evidence" ] || { echo "inventory-review: missing review evidence: $evidence" >&2; exit 2; }
done < "$w/evidence"
exit "$status"
