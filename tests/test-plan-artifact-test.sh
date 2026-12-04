#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- portable readers select artifact observations on Linux; target execution still requires a compatible real host.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan-artifact.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"; mkdir -p "$w/repo/tests" "$w/tools"
for suite in shape plist native; do printf '#!/bin/sh\n# platform: host-agnostic\nexit 88\n' > "$w/repo/tests/$suite.sh"; done
printf 'fixture plist\n' > "$w/repo/input.plist"
printf 'shape\trequested Mach-O slices exist\tartifact,macho-reader\tartifact:program\ttests/shape.sh\t-\nplist\tplist metadata has required keys\tportable-files,plist-reader\tfixture:input.plist\ttests/plist.sh\t-\nnative\tproduct loads on the actual target\tnative-target\tartifact:program\ttests/native.sh\t-\n' > "$w/repo/test-plan.tsv"
printf 'target\tDarwin/x86_64\t10.9\n' > "$w/repo/test-target.tsv"
git -C "$w/repo" add .
for tool in llvm-lipo llvm-otool stevedore; do printf '#!/bin/sh\nexit 99\n' > "$w/tools/$tool"; chmod +x "$w/tools/$tool"; done
printf 'opaque built bytes, never execute\n' > "$w/artifact"
sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/snapshot"
source_hash="$(shasum -a 256 < "$w/snapshot" | cut -c1-64)"; artifact_hash="$(shasum -a 256 < "$w/artifact" | cut -c1-64)"
printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tprogram\t%s\t%s\nend\t2\n' "$source_hash" "$w/artifact" "$artifact_hash" > "$w/artifacts"
S="$here/scripts/test-plan.sh"; snapshot=$w/snapshot; plan_host=Linux/x86_64
run() { want=$1; tier=$2; name=$3; rc=0; PATH="$w/tools:$PATH" sh "$S" --root "$w/repo" --snapshot "$snapshot" --tier "$tier" --host "$plan_host" --artifacts "$w/artifacts" --out "$w/$name.plan" > "$w/out" 2> "$w/error" || rc=$?; [ "$rc" = "$want" ] || { echo "FAIL: artifact planner $name exit $rc, want $want: $(cat "$w/error")"; exit 1; }; }
run 0 artifact after-build
awk -F '\t' '$1=="observation" && $2=="shape" && $3=="selected" {shape=1} $1=="observation" && $2=="plist" && $3=="selected" {plist=1} $1=="observation" && $2=="native" && $3=="deferred" {native=1} END {exit !(shape && plist && native)}' "$w/after-build.plan"
run 2 runtime wrong-target
actual_os="$(uname -s)";actual_arch="$(uname -m)";minimum=-
if [ "$actual_os" = Darwin ]; then
 actual_arch="$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$here/scripts/lib/host-arch.sh"; mavergreen_host_arch)"
 # platform: guarded macOS-only call -- Darwin fixture branch
 minimum="$(sw_vers -productVersion)"
fi
case "$actual_arch" in aarch64) actual_arch=arm64 ;; esac
plan_host=$actual_os/$actual_arch
printf 'target\t%s\t%s\n' "$plan_host" "$minimum" > "$w/repo/test-target.tsv"
snapshot=$w/native.snapshot
sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$snapshot"
source_hash="$(shasum -a 256 < "$snapshot" | cut -c1-64)"
printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tprogram\t%s\t%s\nend\t2\n' "$source_hash" "$w/artifact" "$artifact_hash" > "$w/artifacts"
run 0 runtime actual-native-host
awk -F '\t' '$1=="observation" && $2=="native" && $3=="selected" {ok=1} END {exit !ok}' "$w/actual-native-host.plan"
printf 'changed artifact\n' > "$w/artifact"
run 2 artifact stale-artifact
printf 'PASS: test-plan-artifact\n'
