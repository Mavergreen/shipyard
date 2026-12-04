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
case "$failure" in 'FAIL: '?*);;*)die 2 'supply the exact reviewed FAIL: diagnostic';;esac
[ "$(printf '%s\n' "$failure" | awk 'END{print NR}')" = 1 ] || die 2 'supply one line of failure text'
[ -n "$out" ] || die 2 'select a fresh evidence directory'
case "$out" in /*);;*)out=$PWD/$out;;esac
[ ! -e "$out" ] && [ ! -L "$out" ] || die 2 'the evidence directory already exists'
evidence_root=$(sh "$SELF/repository-root.sh" "$root") || exit 2
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || die 2 'the evidence directory needs an existing parent'
case "$parent/" in "${evidence_root%/}/"*)die 2 'select an evidence directory outside the source checkout';;esac
out=$parent/$(basename "$out")
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || die 2 'the portable fixture tools are unavailable'
policy_version=$(sh "$SELF/code-digest.sh") || exit 2
evidence_work=$(mktemp -d "${TMPDIR:-/tmp}/comment-mutation.XXXXXX");reserved=
trap 'rc=$?;rm -rf "$evidence_work";if [ -n "$reserved" ];then rm -rf "$reserved";fi;exit "$rc"' EXIT
commit=$(sh "$SELF/git-read.sh" "$evidence_root" rev-parse --verify 'HEAD^{commit}') || die 2 'the fixture and source need a committed revision'
sh "$SELF/git-read.sh" "$evidence_root" archive-commit "$commit" > "$evidence_work/source.tar" || die 2 'could not read the complete committed fixture tree'
for state in baseline mutant;do
 mkdir "$evidence_work/$state" "$evidence_work/$state-home" "$evidence_work/$state-temp"
 tar -xf "$evidence_work/source.tar" -C "$evidence_work/$state" || die 2 'could not extract the disposable fixture tree'
done
regular_subject() {
 case "$2" in ''|/*|.|..|../*|./*|*/../*|*/..|*/./*|*/.|*//*|*/)return 2;;esac
 subject=$2
 while [ "${subject%/*}" != "$subject" ];do
  subject=${subject%/*}
  [ -d "$1/$subject" ] && [ ! -L "$1/$subject" ] || return 2
 done
 [ -f "$1/$2" ] && [ ! -L "$1/$2" ]
}
baseline=$evidence_work/baseline
mutant=$evidence_work/mutant
regular_subject "$baseline" "$suite" && regular_subject "$baseline" "$file" ||
 die 2 'source and suite must be regular committed archive subjects'
for subject in "$suite" "$file";do
 sh "$SELF/git-read.sh" "$evidence_root" show "$commit:$subject" > "$evidence_work/committed" ||
  die 2 'source and suite must resolve to committed blobs'
 cmp -s "$evidence_work/committed" "$baseline/$subject" ||
  die 2 'archive attributes changed the selected source or suite bytes'
done
archive_hash=$(evidence_hash "$evidence_work/source.tar") || exit 2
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
run_fixture() {
 state=$1;status=0
 (cd "$evidence_work/$state" &&
  env -i PATH="$PATH" HOME="$evidence_work/$state-home" TMPDIR="$evidence_work/$state-temp/" LC_ALL=C /bin/sh "$suite"
 ) > "$evidence_work/$state.log" 2>&1 || status=$?
}
run_fixture baseline
confirmed=$(sh "$SELF/../run-repo-tests.sh" --classify "$suite" "$status" "$evidence_work/baseline.log") ||
 die 2 'could not classify the baseline fixture'
[ "$confirmed" = pass ] && awk 'NF {last=$0} END{exit last!~/^PASS: .+/}' "$evidence_work/baseline.log" ||
 die 2 'baseline fixture did not finish with a confirmed PASS'
run_fixture mutant
case "$status" in
 0)die 1 'the test passed after deleting the source line';;
 1);;
 *)die 2 "mutation ended with exit $status instead of an assertion failure";;
esac
EXPECTED_REASON=$failure awk 'NF {last=$0} END{exit last!=ENVIRON["EXPECTED_REASON"]}' "$evidence_work/mutant.log" ||
 die 1 'mutation did not finish with the reviewed failure diagnostic'
[ "$policy_version" = "$(sh "$SELF/code-digest.sh")" ] || die 2 'policy code changed while the fixtures were running'
baseline_log=$(evidence_hash "$evidence_work/baseline.log") || exit 2
mutant_log=$(evidence_hash "$evidence_work/mutant.log") || exit 2
encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
{
 printf 'schema\tshipyard-policy/v1\n'
 printf 'identity\trevision\t%s\n' "$commit"
 printf 'identity\tpolicy-code-sha256\t%s\n' "$policy_version"
 printf 'identity\tsource-archive-sha256\t%s\n' "$archive_hash"
 printf 'identity\thost\t%s\n' "$(uname -s)/$(uname -m)"
 printf 'identity\tsuite\t%s\n' "$(encode "$suite")"
 printf 'identity\tsuite-sha256\t%s\n' "$suite_hash"
 printf 'identity\tbaseline-source-sha256\t%s\n' "$before"
 printf 'identity\tmutant-source-sha256\t%s\n' "$after"
 printf 'identity\tbaseline-log-sha256\t%s\n' "$baseline_log"
 printf 'identity\tmutant-log-sha256\t%s\n' "$mutant_log"
 printf 'result\tcomment-mutation-proof\tpass\t%s\t%s\t-\n' "$(encode "$file:$line")" "$(encode "$failure")"
 printf 'end\t11\n'
} > "$evidence_work/report"
sh "$SELF/format.sh" validate "$evidence_work/report" || exit 2
mkdir -m 700 "$out" || die 2 'could not reserve the evidence directory'
reserved=$out
cp "$evidence_work/baseline.log" "$evidence_work/mutant.log" "$out/" || exit 2
cp "$evidence_work/report" "$out/report.pending" || exit 2
mv "$out/report.pending" "$out/report.tsv" || exit 2
reserved=
