#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-inventory-review-test.sh -- acceptance requires a current review record for every source unit, separately from structural validation.
set -eu
LEDGER=; REVIEWS=; EVIDENCE_ROOT=.
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --ledger) LEDGER=$2 ;; --reviews) REVIEWS=$2 ;; --evidence-root) EVIDENCE_ROOT=$2 ;; *) exit 2 ;; esac
  shift 2
done
[ -r "$LEDGER" ] && [ -r "$REVIEWS" ] && [ -d "$EVIDENCE_ROOT" ] || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/inventory-review.XXXXXX")"; trap 'rm -rf "$w"' EXIT
awk -F '\t' '
  /^[[:space:]]*#/ || NF==0 {next}
  FILENAME==ARGV[1] {
    if(NF!=8 || source[$1]++) bad=1
    digest[$1]=$2; next
  }
  {
    if(NF!=4 || seen[$1]++ || !source[$1] || digest[$1]!=$2) {bad=1; next}
    if($3=="pending") pending++
    else if($3=="rejected") {rejected++; if($4=="-")bad=1}
    else if($3=="accepted") {accepted++; if($4=="-")bad=1}
    else bad=1
    if($3!="pending") print $4
  }
  END {
    for(k in source) {total++; if(!seen[k])bad=1}
    if(!total)bad=1
    printf "inventory-review: %d accepted, %d pending, %d rejected; structural coverage is a separate prerequisite\n", accepted,pending,rejected > "/dev/stderr"
    exit (bad || pending) ? 2 : (rejected ? 1 : 0)
  }
' "$LEDGER" "$REVIEWS" > "$w/evidence" 2> "$w/summary" && status=0 || status=$?
cat "$w/summary"
while IFS= read -r evidence; do
  case "$evidence" in ''|-|/*|..|../*|*/../*|*/..|./*|*/./*|*//*) echo 'inventory-review: unsafe evidence reference' >&2; exit 2 ;; esac
  [ -s "$EVIDENCE_ROOT/$evidence" ] || { echo "inventory-review: missing review evidence: $evidence" >&2; exit 2; }
done < "$w/evidence"
exit "$status"
