#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-evidence.sh -- evidence records actual exit status and rejects missing/skipped/stale observations independently of success text.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/test-evidence-test.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$w/dist"
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "PASS claim before measurement\\n"\n[ "$(cat input)" = measured ]\n' > "$r/tests/behavior.sh"
cp "$r/tests/behavior.sh" "$w/original-suite"
printf 'measured\n' > "$r/input"
printf 'behavior\tactual fixture behavior\tportable-files\tfixture:input\ttests/behavior.sh\t-\n' > "$r/test-plan.tsv"
cp "$r/test-plan.tsv" "$w/original-declarations"
git -C "$r" add .
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
make_plan() {
 name=$1
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/$name.snapshot" --tier checkout --host "$host" --out "$w/$name.plan"
}
run() {
 name=$1;expected=$2
 rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$name.plan" --evidence "$w/$name.evidence") > "$w/$name.out" 2> "$w/$name.error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name producer exit $rc, want $expected";cat "$w/$name.error";exit 1; }
}
verify() {
 plan_name=$1;evidence_name=$2;report_name=$3;expected=$4
 rc=0;sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/$plan_name.plan" --evidence "$w/$evidence_name.evidence" --dist "$w/dist" --out "$w/$report_name.report" > "$w/verify-out" 2> "$w/verify-error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $report_name verifier exit $rc, want $expected";cat "$w/verify-error";exit 1; }
}
make_plan measured
run measured 0
verify measured measured verified 0
sh "$here/scripts/policy/format.sh" validate "$w/verified.report"
awk -F '\t' '$1=="result" && $2=="test-evidence-complete" && $3=="pass" {ok=1} END{exit !ok}' "$w/verified.report" || { echo 'FAIL: actual measured fixture did not receive complete proof';exit 1; }
cp -R "$w/measured.evidence" "$w/aliased.evidence"
mv "$w/aliased.evidence/logs" "$w/outside-logs"
ln -s "$w/outside-logs" "$w/aliased.evidence/logs"
verify measured aliased escaped-log-directory 2
awk -F '\t' '$1=="identity" {v[$2]=$3} END{exit !(v["tier"]=="checkout" && v["execution-authority"]=="none" && length(v["source-snapshot-sha256"])==64 && length(v["evidence-stream-sha256"])==64)}' "$w/verified.report" || { echo 'FAIL: verified report omitted its tier or bound evidence identities';exit 1; }
cp -R "$w/measured.evidence" "$w/missing.evidence"
rm "$w/missing.evidence/results.tsv"
verify measured missing missing-observation 2
cp -R "$w/measured.evidence" "$w/truncated.evidence"
sed '$d' "$w/truncated.evidence/results.tsv" > "$w/truncated-records";cp "$w/truncated-records" "$w/truncated.evidence/results.tsv"
verify measured truncated incomplete-stream 2
# spec: scripts/test-evidence.sh -- A complete frame without its selected observation is still incomplete coverage.
cp -R "$w/measured.evidence" "$w/omitted.evidence"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation"{next} $1=="end"{$2=n;print;next} {print;if($1!="schema")n++}' "$w/omitted.evidence/results.tsv" > "$w/omitted-records"
cp "$w/omitted-records" "$w/omitted.evidence/results.tsv"
verify measured omitted selected-observation-omitted 2
printf '\n# changed test bytes\n' >> "$r/tests/behavior.sh"
verify measured measured changed-suite 2
cp "$w/original-suite" "$r/tests/behavior.sh"
printf 'unmeasured\n' > "$r/input"
verify measured measured changed-input 2
# spec: scripts/test-evidence.sh -- Both source versions contain PASS text; only actual behavior determines the result.
make_plan failed-behavior
run failed-behavior 1
verify failed-behavior failed-behavior real-failure 1
printf 'measured\n' > "$r/input"
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "PASS claim\\n"\nexit 77\n' > "$r/tests/behavior.sh"
make_plan skipped
run skipped 1
verify skipped skipped required-skip 1
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "1..1\\nok 1 fake observation # skip unavailable\\n"\n' > "$r/tests/behavior.sh"
make_plan tap-skip
run tap-skip 1
verify tap-skip tap-skip tap-case-skip 1
# spec: scripts/test-evidence.sh -- Argument data is literal at execution too; no caller credential reaches the suite.
cat > "$r/tests/behavior.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
[ "$#" = 1 ] && [ "$1" = '$(touch arg-evaluated)' ]
[ "${GH_TOKEN+x}" != x ] && [ "${GITHUB_TOKEN+x}" != x ] && [ "${SSH_AUTH_SOCK+x}" != x ]
[ "$(cat input)" = measured ]
SUITE
printf '$(touch arg-evaluated)\n' > "$r/argv"
printf 'behavior\tactual fixture behavior\tportable-files\tfixture:input\ttests/behavior.sh\targv\n' > "$r/test-plan.tsv"
make_plan literal-arguments
GH_TOKEN=fixture-not-a-secret GITHUB_TOKEN=fixture-not-a-secret SSH_AUTH_SOCK=fixture run literal-arguments 0
[ ! -e "$r/arg-evaluated" ] || { echo 'FAIL: execution evaluated argument data';exit 1; }
verify literal-arguments literal-arguments literal-argument-proof 0
rm "$r/argv";cp "$w/original-declarations" "$r/test-plan.tsv"
cat > "$r/tests/behavior.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
set -eu
trap 'exit 0' EXIT
: "$REQUIRED_BUT_ABSENT"
SUITE
make_plan masked-shell-death
run masked-shell-death 1
verify masked-shell-death masked-shell-death masked-shell-proof 1
cp "$w/original-suite" "$r/tests/behavior.sh"
printf '#!/usr/bin/env python3\n# platform: host-agnostic\npass\n' > "$r/tests/unsupported.py"
printf '#!/bin/sh\n# platform: host-agnostic\nprintf executed > "%s"\n' "$w/unexpected-execution" > "$r/tests/behavior.sh"
printf 'behavior\tactual fixture behavior\tportable-files\tfixture:input\ttests/behavior.sh\t-\nunsupported\tunsupported observation provider\tportable-files\tfixture:input\ttests/unsupported.py\t-\n' > "$r/test-plan.tsv"
make_plan unsupported-provider
run unsupported-provider 2
[ ! -e "$w/unexpected-execution" ] || { echo 'FAIL: incomplete execution selection ran an earlier producer';exit 1; }
rm "$r/tests/unsupported.py";cp "$w/original-declarations" "$r/test-plan.tsv"
# spec: scripts/test-evidence.sh -- Syntactically complete empty plans cannot produce clean execution evidence.
cp "$w/original-suite" "$r/tests/behavior.sh"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation"{next} $1=="summary"{$2=0} $1=="end"{$2=n;print;next} {print;if($1!="schema")n++}' "$w/measured.plan" > "$w/empty.plan"
run empty 2
printf 'PASS: test-evidence\n'
