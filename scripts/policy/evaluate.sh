#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-check-test.sh -- only complete registered runners can contribute a successful verdict.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
ROOT=.; TIER=checkout; SNAPSHOT=; REPORT=; KIND=auto; PREPARED=; pending=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --root) ROOT=$2 ;; --tier) TIER=$2 ;; --snapshot) SNAPSHOT=$2 ;; --report) REPORT=$2 ;; --kind) KIND=$2 ;; --prepared) PREPARED=$2 ;; *) exit 2 ;; esac
  shift 2
done
case "$TIER" in checkout) ;; operation) [ -n "$PREPARED" ] || exit 2 ;; *) echo "policy-evaluate: $TIER tier not implemented; later proof is required" >&2; exit 2 ;; esac
[ -n "$REPORT" ] && [ -r "$SNAPSHOT" ] || exit 2
sh "$SELF/format.sh" validate "$SNAPSHOT" || exit 2
awk -F '\t' '
  $1=="subject" {subjects++; if($7 !~ /^(tracked|candidate)$/)bad=1; next}
  $1=="identity" {if($2=="mode") {modes++; if($3 !~ /^(git|export)$/)bad=1}; next}
  $1=="schema" || $1=="end" || $1=="index-diff" {next}
  {bad=1}
  END {exit (bad || !subjects || modes!=1) ? 2 : 0}
' "$SNAPSHOT" || { echo 'policy-evaluate: source subjects, known provenance and one source mode are required' >&2; exit 2; }
sh "$SELF/registry.sh" validate > /dev/null || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-evaluate.XXXXXX")"
trap 'st=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
status=0; deferred=0
awk -F '\t' '$0 !~ /^#/ && NF {print}' "$SELF/registry.tsv" > "$w/rules"
tab="$(printf '\t')"
append_verdicts() {
  if [ "$rc" != 0 ] || ! sh "$SELF/format.sh" validate "$w/runner" 2> "$w/runner-error" ||
     ! awk -F '\t' -v id="$id" '
      $1=="schema" || $1=="end" {next}
      $1!="result" || $2!=id || $4=="" || $5=="" || ($3=="blocked" && ($5=="-" || $6=="" || $6=="-")) {bad=1}
      $1=="result" {n++}
      END{exit bad || !n}
     ' "$w/runner";then
    printf 'result\t%s\tblocked\t.\trunner did not produce complete matching evidence\trestore the registered runner and its prerequisites\n' "$id" >> "$w/report"
  else
    awk -F '\t' '$1=="result"' "$w/runner" >> "$w/report"
  fi
}
evidence_runner=;evidence_id=
while IFS="$tab" read -r id tier applicability runner subjects exception explanation state operation trigger prerequisite fixture; do
  if [ "$state" = planned ]; then
    printf 'deferred\t%s\t%s\n' "$id" "$prerequisite" >> "$w/report"
    deferred=$((deferred+1)); continue
  fi
  [ "$tier" = "$TIER" ] || continue
  [ "$TIER" != operation ] || [ "$operation" = prepare ] || continue
  if [ "$operation" = verify-results ];then
    [ -z "$evidence_runner" ] || exit 2
    evidence_runner=$runner;evidence_id=$id
    continue
  fi
  rc=0
  set -- "$id" --root "$ROOT" --snapshot "$SNAPSHOT" --kind "$KIND"
  [ "$TIER" = checkout ] || set -- "$@" --prepared "$PREPARED"
  sh "$SELF/$runner" "$@" > "$w/runner" || rc=$?
  append_verdicts
done < "$w/rules"
if [ -n "$evidence_runner" ];then
  id=$evidence_id;rc=0
  sh "$SELF/$evidence_runner" "$id" --results "$w/report" > "$w/runner" || rc=$?
  append_verdicts
fi
pass=0; fail=0; exempt=0; blocked=0; na=0
awk -F '\t' '$1=="result" {n[$3]++} END {printf "%d %d %d %d %d\n", n["pass"],n["fail"],n["exempt-with-record"],n["blocked"],n["not-applicable"]}' "$w/report" > "$w/counts"
read -r pass fail exempt blocked na < "$w/counts"
[ "$fail" = 0 ] || status=1
[ "$blocked" = 0 ] || status=2
shasum -a 256 "$SELF/registry.tsv" > "$w/policy-hash" || exit 2
read -r registry_hash rest < "$w/policy-hash"
policy_version="dev-$registry_hash"
[ ! -f "$SELF/version" ] || IFS= read -r policy_version < "$SELF/version"
subjects="$(awk -F '\t' '$1=="subject" {n++} END {print n+0}' "$SNAPSHOT")"
printf 'summary\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$policy_version" "$TIER" "$subjects" "$pass" "$fail" "$exempt" "$blocked" "$na" "$deferred" >> "$w/report"
records="$(($(wc -l < "$w/report") - 1))"
printf 'end\t%s\n' "$records" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
[ ! -d "$REPORT" ] || exit 2
pending="$(mktemp "$REPORT.pending.XXXXXX")" || exit 2
cp "$w/report" "$pending" || exit 2
mv -f "$pending" "$REPORT" || exit 2
pending=
finished=1
exit "$status"
