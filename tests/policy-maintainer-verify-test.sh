#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/maintainer-test-verify.sh -- bind both required Mac reports to the exact release plan and suite sets.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-verify.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
git init -q "$r"
git -C "$r" config user.email t@example.invalid
git -C "$r" config user.name t
mkdir -p "$r/scripts" "$r/tests"
printf '10.9 tests/old.sh\ngolden-gate tests/new.sh\n' > "$r/tests/maintainer-tests"
printf '#!/bin/sh\n' > "$r/tests/old.sh"
cp "$r/tests/old.sh" "$r/tests/new.sh"
git -C "$r" add -A
git -C "$r" commit -qm base
before=$(git -C "$r" rev-parse HEAD)
printf 'new native source\n' > "$r/scripts/native"
git -C "$r" add -A
git -C "$r" commit -qm release
git -C "$r" tag v1.0.1234
release=$(git -C "$r" rev-parse HEAD)
status=0
sh "$here/scripts/policy/maintainer-test-plan.sh" --root "$r" --previous "$before" --release "$release" --out "$w/plan" || status=$?
[ "$status" = 1 ] || exit 1
plan_sha=$(shasum -a 256 < "$w/plan" | awk '{print $1}')
report() {
 box=$1;os=$2;arch=$3;suite=$4
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tmaintainer-test-result\nidentity\texecution-authority\tnone\n'
 printf 'identity\trelease-commit\t%s\nidentity\trelease-tag\tv1.0.1234\nidentity\tbox\t%s\n' "$release" "$box"
 printf 'identity\tos-version\t%s\nidentity\thardware-arch\t%s\n' "$os" "$arch"
 printf 'identity\tplan-sha256\t%s\nidentity\treceipt-sha256\t%s\nidentity\ttest-log-sha256\t%s\n' "$plan_sha" "$plan_sha" "$plan_sha"
 printf 'result\tshipyard-maintainer-host-tests\tpass\t%s:%s\tmaintainer runner reported PASS\t-\nend\t11\n' "$box" "$suite"
}
report 10.9 10.9.5 x86_64 tests/old.sh > "$w/old"
report golden-gate 26.1 arm64 tests/new.sh > "$w/new"
fail() { printf 'FAIL: policy-maintainer-verify: %s\n' "$*" >&2;exit 1; }
verify() {
 wanted=$1;mavericks=$2;modern=$3
 status=0
 sh "$here/scripts/policy/maintainer-test-verify.sh" --root "$r" --previous "$before" --version v1.0.1234 \
  --mavericks "$mavericks" --modern-mac "$modern" > "$w/result" 2> "$w/log" || status=$?
 [ "$status" = "$wanted" ] || { cat "$w/log";fail "exit $status, expected $wanted"; }
 if [ "$wanted" = 2 ];then
  [ ! -s "$w/result" ] || fail 'mismatched evidence was exposed'
 else
  sh "$here/scripts/policy/format.sh" validate "$w/result"
 fi
}
verify 0 "$w/old" "$w/new"
awk -F '\t' '$1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="pass" {n++}
 END{exit n!=2}' "$w/result" || fail 'both matched host suites were not reported'
verify 2 "$w/old" "$w/old"
sed 's/26.1/10.9.5/' "$w/new" > "$w/unsupported"
verify 2 "$w/old" "$w/unsupported"
sed 's|tests/new.sh|tests/old.sh|' "$w/new" > "$w/wrong-suite"
verify 2 "$w/old" "$w/wrong-suite"
tab=$(printf '\t')
sed "s/plan-sha256${tab}./plan-sha256${tab}x/" "$w/new" > "$w/wrong-plan"
verify 2 "$w/old" "$w/wrong-plan"
sed "s/${tab}pass${tab}/${tab}fail${tab}/;s/PASS/FAIL/" "$w/new" > "$w/failed"
verify 1 "$w/old" "$w/failed"
printf 'PASS: policy-maintainer-verify\n'
