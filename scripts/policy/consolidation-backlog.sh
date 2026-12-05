#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-consolidation-backlog-test.sh -- keep published backlog work and require declared landings to carry tracked evidence.
set -eu
LC_ALL=C;export LC_ALL
GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -ge 3 ] && [ -d "$1" ] || {
 printf '%s\n' 'usage: consolidation-backlog.sh ROOT BASE HEAD [LANDED_TASK ...]' >&2;exit 2;
}
root=$1;base=$2;head=$3;shift 3
ledger=scripts/policy/consolidation-backlog.tsv
w=$(mktemp -d "${TMPDIR:-/tmp}/consolidation-backlog.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'consolidation-backlog: %s\n' "$1" >&2;exit 2; }
observe() { sh "$SELF/git-read.sh" "$root" "$@"; }
commit() {
 case "$1" in ''|-*)return 2;;esac
 observe rev-parse --verify "$1^{commit}"
}
read_ledger() {
 observe ls-tree "$1" -- "$ledger" > "$w/tree" &&
 awk -F '\t' 'NR==1 && $1~/^100644 blob [a-f0-9]+$/ {found=1} END{exit !(NR==1 && found)}' "$w/tree" &&
 observe show "$1:$ledger" > "$2"
}
before=$(commit "$base") && after=$(commit "$head") &&
 observe ancestor "$before" "$after" || blocked 'the review range must descend from its selected base'
read_ledger "$before" "$w/before" && read_ledger "$after" "$w/after" ||
 blocked 'the backlog must be a committed regular file at both revisions'
: > "$w/landings"
for task do
 case "$task" in ''|*[!a-z0-9-]*)blocked 'invalid declared task ID';;esac
 printf '%s\n' "$task" >> "$w/landings"
done
awk -F '\t' -f "$SELF/consolidation-backlog.awk" "$w/before" "$w/after" "$w/landings" > "$w/raw" ||
 blocked 'the backlog or declared landing list is malformed'
sort "$w/raw" > "$w/observations"
tab=$(printf '\t')
status=0
: > "$w/rows"
while IFS="$tab" read -r type subject value;do
 case "$type" in
  fail)
   printf 'result\tpolicy-backlog-local\tfail\t%s\t%s\tkeep the stable task and record its actual state\n' "$subject" "$value" >> "$w/rows"
   [ "$status" = 2 ] || status=1;;
  evidence)
   if observe ls-tree "$after" -- "$value" > "$w/tree" &&
      awk -F '\t' 'NR==1 && $1~/^100(644|755) blob [a-f0-9]+$/ {found=1} END{exit !(NR==1 && found)}' "$w/tree" &&
      observe show "$after:$value" > /dev/null;then
    printf 'result\tpolicy-backlog-local\tpass\t%s\tdeclared landing has tracked evidence\t-\n' "$subject" >> "$w/rows"
   else
    printf 'result\tpolicy-backlog-local\tblocked\t%s\tlanding evidence is unavailable\tcommit its tracked evidence with the backlog update\n' "$subject" >> "$w/rows"
    status=2
   fi;;
 esac
done < "$w/observations"
if [ ! -s "$w/rows" ];then
 printf 'result\tpolicy-backlog-local\tpass\t%s\tpublished tasks and states were retained\t-\n' "$ledger" > "$w/rows"
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tbacklog-base\t%s\nidentity\tbacklog-head\t%s\n' "$before" "$after"
 cat "$w/rows"
 printf 'end\t%s\n' "$(awk 'END{print NR+2}' "$w/rows")"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
