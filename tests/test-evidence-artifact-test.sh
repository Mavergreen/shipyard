#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-evidence.sh -- artifact observations bind built bytes and declared roles; neither a different dist nor a success token proves behavior.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-evidence.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$w/dist"
printf '#!/bin/sh\n# platform: host-agnostic\nsh "$SHIPYARD_TEST_INPUT"\n' > "$r/tests/behavior.sh"
printf 'behavior\tbuilt artifact really performs behavior\tartifact\tartifact:program\ttests/behavior.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
printf '#!/bin/sh\nprintf "PASS token is not proof\\n"\nexit 0\n' > "$w/dist/program"
cp "$w/dist/program" "$w/original-artifact"
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
make_plan() {
 name=$1;subject=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 source=$(shasum -a 256 < "$w/$name.snapshot" | cut -c1-64);artifact=$(shasum -a 256 < "$subject" | cut -c1-64)
 printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tprogram\t%s\t%s\nend\t2\n' "$source" "$subject" "$artifact" > "$w/$name.bindings"
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/$name.snapshot" --tier artifact --host "$host" --artifacts "$w/$name.bindings" --out "$w/$name.plan"
}
run() {
 name=$1;expected=$2
 rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$name.plan" --artifacts "$w/$name.bindings" --dist "$w/dist" --evidence "$w/$name.evidence") > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name producer exit $rc expected $expected";cat "$w/error";exit 1; }
}
verify() {
 plan=$1;evidence=$2;report=$3;expected=$4;dist=$5
 rc=0;sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/$plan.plan" --evidence "$w/$evidence.evidence" --dist "$dist" --out "$w/$report.report" > "$w/verify-out" 2> "$w/verify-error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $report verification exit $rc expected $expected";cat "$w/verify-error";exit 1; }
}
make_plan measured "$w/dist/program"
run measured 0
verify measured measured actual-built-bytes 0 "$w/dist"
mkfifo "$w/dist/unmeasurable"
verify measured measured unsupported-dist-entry 2 "$w/dist"
rm "$w/dist/unmeasurable"
printf '#!/bin/sh\nprintf "PASS token is not proof\\n"\nexit 1\n' > "$w/dist/program"
verify measured measured changed-binary 2 "$w/dist"
# spec: scripts/test-evidence.sh -- Both artifacts contain PASS; only their actual behavior differs.
make_plan real-failure "$w/dist/program"
run real-failure 1
verify real-failure real-failure failed-behavior 1 "$w/dist"
cp "$w/original-artifact" "$w/dist/program"
mkdir "$w/other-dist";cp "$w/original-artifact" "$w/other-dist/program"
verify measured measured wrong-dist 2 "$w/other-dist"
mv "$w/dist/program" "$w/dist/renamed"
verify measured measured renamed-with-old-binding 2 "$w/dist"
make_plan renamed "$w/dist/renamed"
run renamed 0
verify renamed renamed renamed-with-new-binding 0 "$w/dist"
chmod u+x "$w/dist/renamed"
verify renamed renamed changed-artifact-mode 2 "$w/dist"
chmod u-x "$w/dist/renamed"
cp "$w/original-artifact" "$w/dist/unlisted"
verify renamed renamed unplanned-dist-subject 2 "$w/dist"
rm "$w/dist/unlisted"
cp -R "$w/renamed.evidence" "$w/missing.evidence"
rm "$w/missing.evidence/artifact-bindings.tsv"
verify renamed missing missing-artifact-binding 2 "$w/dist"
# spec: scripts/test-evidence.sh -- Matching bytes elsewhere cannot certify this dist.
cp "$w/original-artifact" "$w/outside-artifact"
make_plan escaped "$w/outside-artifact"
run escaped 2
printf 'PASS: test-evidence-artifact\n'
