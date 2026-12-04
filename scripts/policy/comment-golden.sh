#!/bin/sh
# platform: host-agnostic
#   usage: comment-golden.sh --root ROOT --producer FILE.sh --golden FILE --failure 'FAIL: ...' --out NEW_DIR [-- ARG...]
# spec: tests/policy-comment-golden-test.sh -- compare an actual producer's stdout to an exact reviewed binary fixture.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;producer=;golden=;failure=;out=
die() { printf 'comment-golden: %s\n' "$2" >&2;exit "$1"; }
while [ $# -gt 0 ];do
 [ "$1" != -- ] || { shift;break; }
 [ $# -ge 2 ] || die 2 "missing value for $1"
 case "$1" in
  --root)root=$2;;--producer)producer=$2;;--golden)golden=$2;;
  --failure)failure=$2;;--out)out=$2;;
  *)die 2 "unknown option $1";;
 esac
 shift 2
done
case "$producer" in *.sh);;*)die 2 'select a tracked shell producer';;esac
[ "$producer" != "$golden" ] || die 2 'select a fixture distinct from the producer'
. "$SELF/comment-fixtures.sh"
comment_prepare
comment_extract fixture
fixture=$evidence_work/fixture
comment_require_blob "$fixture" "$producer"
comment_require_blob "$fixture" "$golden"
cp "$fixture/$golden" "$evidence_work/golden.bin" || exit 2
producer_hash=$(evidence_hash "$fixture/$producer") || exit 2
golden_hash=$(evidence_hash "$evidence_work/golden.bin") || exit 2
status=0
comment_in_archive fixture "$producer" "$@" > "$evidence_work/actual.bin" 2> "$evidence_work/producer.log" || status=$?
[ "$status" = 0 ] || die 2 "the wire producer ended with exit $status"
status=0
cmp -s "$evidence_work/golden.bin" "$evidence_work/actual.bin" || status=$?
case "$status" in
 0);;
 1)printf '%s\n' "$failure" >&2;exit 1;;
 *)die 2 'the wire comparison could not read complete output';;
esac
actual_hash=$(evidence_hash "$evidence_work/actual.bin") || exit 2
log_hash=$(evidence_hash "$evidence_work/producer.log") || exit 2
: > "$evidence_work/arguments"
for arg do printf '%s\000' "$arg" >> "$evidence_work/arguments";done
args_hash=$(evidence_hash "$evidence_work/arguments") || exit 2
{
 comment_identity
 printf 'identity\tproducer\t%s\n' "$(encode "$producer")"
 printf 'identity\tproducer-sha256\t%s\n' "$producer_hash"
 printf 'identity\tgolden-sha256\t%s\n' "$golden_hash"
 printf 'identity\tactual-sha256\t%s\n' "$actual_hash"
 printf 'identity\tproducer-log-sha256\t%s\n' "$log_hash"
 printf 'identity\tproducer-argc\t%s\n' "$#"
 printf 'identity\tproducer-argv-sha256\t%s\n' "$args_hash"
 printf 'result\tcomment-wire-golden\tpass\t%s\t%s\t-\n' "$(encode "$golden")" "$(encode "$failure")"
 comment_conversion_diagnostic "$golden"
 printf 'end\t13\n'
} > "$evidence_work/report"
comment_publish "$evidence_work/actual.bin" "$evidence_work/producer.log"
