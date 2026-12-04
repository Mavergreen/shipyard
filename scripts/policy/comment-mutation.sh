#!/bin/sh
# platform: host-agnostic
#   usage: comment-mutation.sh --root ROOT --suite tests/FILE.sh --file FILE --delete-line N --failure 'FAIL: ...' --out NEW_DIR
# spec: tests/policy-comment-mutation-test.sh -- reviewed source and suite run from a fixed commit; only the intended diagnostic proves the mutation.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;suite=;file=;line=;failure=;out=
die() { printf 'comment-mutation: %s\n' "$2" >&2;exit "$1"; }
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || die 2 "missing value for $1"
 case "$1" in
  --root)root=$2;;--suite)suite=$2;;--file)file=$2;;
  --delete-line)line=$2;;--failure)failure=$2;;--out)out=$2;;
  *)die 2 "unknown option $1";;
 esac
 shift 2
done
case "$suite" in tests/*.sh);;*)die 2 'select a tracked shell suite under tests/';;esac
case "$line" in ''|0|0*|*[!0-9]*)die 2 'select one positive source line';;esac
[ "${#line}" -le 8 ] || die 2 'select a supported source line number'
[ "$suite" != "$file" ] || die 2 'select a different source subject from the test fixture'
. "$SELF/comment-fixtures.sh"
comment_prepare
comment_extract baseline
comment_extract mutant
baseline=$evidence_work/baseline
mutant=$evidence_work/mutant
comment_require_blob "$baseline" "$suite"
comment_require_blob "$baseline" "$file"
before=$(evidence_hash "$baseline/$file") || exit 2
suite_hash=$(evidence_hash "$baseline/$suite") || exit 2
tr -d '\000' < "$baseline/$file" > "$evidence_work/text"
cmp -s "$baseline/$file" "$evidence_work/text" || die 2 'select a text source subject'
tail -c 1 "$baseline/$file" > "$evidence_work/last"
[ "$(od -An -v -tu1 "$evidence_work/last" | awk '{print $1}')" = 10 ] ||
 die 2 'the selected source needs a final line feed'
awk -v line="$line" '
 NR==line {found=($0~/[^[:space:]]/ && $0!~/^[[:space:]]*#/);next}
 {print}
 END{exit !found}
' "$baseline/$file" > "$evidence_work/deleted" || die 2 'the selected source line is missing, blank or a comment'
cat "$evidence_work/deleted" > "$mutant/$file"
after=$(evidence_hash "$mutant/$file") || exit 2
[ "$before" != "$after" ] || die 2 'source deletion produced no mutation'
status=0
comment_in_archive baseline "$suite" > "$evidence_work/baseline.log" 2>&1 || status=$?
confirmed=$(sh "$SELF/../run-repo-tests.sh" --classify "$suite" "$status" "$evidence_work/baseline.log") ||
 die 2 'could not classify the baseline fixture'
[ "$confirmed" = pass ] && awk 'NF {last=$0} END{exit last!~/^PASS: .+/}' "$evidence_work/baseline.log" ||
 die 2 'baseline fixture did not finish with a confirmed PASS'
status=0
comment_in_archive mutant "$suite" > "$evidence_work/mutant.log" 2>&1 || status=$?
case "$status" in
 0)die 1 'the test passed after deleting the source line';;
 1);;
 *)die 2 "mutation ended with exit $status instead of an assertion failure";;
esac
EXPECTED_REASON=$failure awk 'NF {last=$0} END{exit last!=ENVIRON["EXPECTED_REASON"]}' "$evidence_work/mutant.log" ||
 die 1 'mutation did not finish with the reviewed failure diagnostic'
baseline_log=$(evidence_hash "$evidence_work/baseline.log") || exit 2
mutant_log=$(evidence_hash "$evidence_work/mutant.log") || exit 2
{
 comment_identity
 printf 'identity\tsuite\t%s\n' "$(encode "$suite")"
 printf 'identity\tsuite-sha256\t%s\n' "$suite_hash"
 printf 'identity\tbaseline-source-sha256\t%s\n' "$before"
 printf 'identity\tmutant-source-sha256\t%s\n' "$after"
 printf 'identity\tbaseline-log-sha256\t%s\n' "$baseline_log"
 printf 'identity\tmutant-log-sha256\t%s\n' "$mutant_log"
 printf 'result\tcomment-mutation-proof\tpass\t%s\t%s\t-\n' "$(encode "$file:$line")" "$(encode "$failure")"
 comment_conversion_diagnostic "$file:$line"
 printf 'end\t12\n'
} > "$evidence_work/report"
comment_publish "$evidence_work/baseline.log" "$evidence_work/mutant.log"
