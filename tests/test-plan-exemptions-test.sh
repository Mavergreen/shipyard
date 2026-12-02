#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- a narrow recorded host gap is visible as an exception, never as executed test proof.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan-exemptions.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";mkdir "$w/repo/tests"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 88\n' > "$w/repo/tests/native.sh"
printf 'native\tprogram loads on its target\tnative-target\tartifact:program\ttests/native.sh\t-\n' > "$w/repo/test-plan.tsv"
printf 'tracked evidence of the temporary host gap\n' > "$w/repo/evidence"
actual_os="$(uname -s)";actual_arch="$(uname -m)"
case "$actual_arch" in aarch64) actual_arch=arm64 ;; esac
if [ "$actual_os" = Darwin ]; then actual_arch="$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$here/scripts/lib/host-arch.sh";mavergreen_host_arch)";other=Linux/$actual_arch;minimum=-
else other=Darwin/$actual_arch;minimum=10.9;fi
host=$actual_os/$actual_arch
printf 'target\t%s\t%s\n' "$other" "$minimum" > "$w/repo/test-target.tsv"
git -C "$w/repo" add .
sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/initial-snapshot"
context="$(sh "$here/scripts/policy/test-context-digest.sh" "$w/initial-snapshot")"
entry_hash="$(shasum -a 256 < "$w/repo/tests/native.sh" | cut -c1-64)"
printf 'native\t%s\t%s\t%s\tknown target host unavailable\tevidence\tcompatible host becomes available\ttarget-observation\tprovision-native-host\n' "$entry_hash" "$context" "$host" > "$w/repo/test-exemptions.tsv"
printf 'opaque artifact bytes\n' > "$w/artifact"
artifact_hash="$(shasum -a 256 < "$w/artifact" | cut -c1-64)"
run() {
 want=$1; name=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/$name.snapshot"
 source_hash="$(shasum -a 256 < "$w/$name.snapshot" | cut -c1-64)"
 printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tprogram\t%s\t%s\nend\t2\n' "$source_hash" "$w/artifact" "$artifact_hash" > "$w/artifacts"
 rc=0; sh "$here/scripts/test-plan.sh" --root "$w/repo" --snapshot "$w/$name.snapshot" --tier runtime --host "$host" --artifacts "$w/artifacts" --out "$w/$name.plan" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: exemption $name exit $rc, want $want: $(cat "$w/error")";exit 1; }
}
run 0 scoped
awk -F '\t' '$1=="observation" && $3=="exempt-with-record" {exempt=1} $1=="exemption" && $2=="native" {record=1} END {exit !(exempt && record)}' "$w/scoped.plan"
printf 'changed source fact\n' >> "$w/repo/evidence"
run 2 stale
printf 'PASS: test-plan-exemptions\n'
