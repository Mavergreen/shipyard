#!/bin/sh
# platform: host-agnostic
# spec: scripts/verify-policy-host.sh -- the enforcement host profile discovers new policy suites and never accepts empty coverage or a bare exit zero.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-host-profile.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
# spec: scripts/policy/code-digest.sh -- the real scripts tree includes the shared digest dependencies.
mkdir -p "$r/scripts" "$r/tests"
cp -R "$here/scripts/." "$r/scripts/"
printf '#!/bin/sh\nprintf "PASS: policy-new\\n"\n' > "$r/tests/policy-new-test.sh"
git -C "$r" init -q
commit() { git -C "$r" add .;git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm fixture; }
run() {
 want=$1;name=$2;commit;rc=0
 sh "$r/scripts/verify-policy-host.sh" --profile enforcement --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
}
cat > "$r/tests/policy-new-test.sh" <<'SCRIPT'
#!/bin/sh
if git config --local --get remote.origin.url >/dev/null 2>&1;then exit 1;fi
printf 'PASS: policy-new\n'
SCRIPT
run 0 discovered
awk -F '\t' '$1=="identity" && $2=="profile" && $3=="policy-host-enforcement/v2" {profile=1} $1=="identity" && $2=="policy-code-sha256" && length($3)==64 && $3!~/[^0-9a-f]/ {code=1} $1=="result" && $2=="host-policy-new" && $3=="pass" {found=1} END{exit !(profile && code && found)}' "$w/discovered.report"
cat > "$r/tests/policy-new-test.sh" <<'SCRIPT'
#!/bin/sh
[ "$(git config --local --get remote.origin.url)" = https://github.com/Example/profile-fixture ] || exit 1
printf 'PASS: policy-new\n'
SCRIPT
git -C "$r" remote add origin https://github.com/Example/profile-fixture
run 0 literal-source-origin
git -C "$r" remote remove origin
catalog=$(sh "$r/scripts/verify-policy-host.sh" --profile enforcement --list)
[ "$catalog" = policy-new ] || { echo "FAIL: host proof and its catalog disagree: $catalog";exit 1; }
rc=0
sh "$r/scripts/verify-policy-host.sh" --list --out "$w/list.report" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 2 ] && [ ! -e "$w/list.report" ] || { echo 'FAIL: list accepted a reporting path';exit 1; }
printf '#!/bin/sh\nexit 0\n' > "$r/tests/policy-new-test.sh"
run 2 missing-completion-marker
awk -F '\t' '$1=="result" && $2=="host-policy-new" && $3=="blocked" {found=1} END{exit !found}' "$w/missing-completion-marker.report"
printf '#!/bin/sh\nprintf "PASS: policy-new\\n"\nexit 77\n' > "$r/tests/policy-new-test.sh"
run 2 missing-required-tool
awk -F '\t' '$1=="result" && $2=="host-policy-new" && $3=="blocked" {found=1} END{exit !found}' "$w/missing-required-tool.report"
cat > "$r/tests/policy-new-test.sh" <<'SCRIPT'
#!/bin/sh
set -eu
trap 'exit 0' EXIT
printf 'PASS: policy-new\n'
unset HOST_PROFILE_REQUIRED_VALUE
: "$HOST_PROFILE_REQUIRED_VALUE"
SCRIPT
run 1 masked-shell-death
awk -F '\t' '$1=="result" && $2=="host-policy-new" && $3=="fail" {found=1} END{exit !found}' "$w/masked-shell-death.report"
printf '#!/bin/sh\nprintf "PASS: policy-new\\n1..1\\nok 1 required behavior # SKIP unavailable\\n"\n' > "$r/tests/policy-new-test.sh"
run 1 required-tap-skip
cat > "$r/tests/policy-new-test.sh" <<'SCRIPT'
#!/bin/sh
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
printf '\n# changed during test\n' >> "$root/scripts/policy/registry.tsv"
printf 'PASS: policy-new\n'
SCRIPT
run 2 changed-code
[ ! -e "$w/changed-code.report" ] || { echo 'FAIL: changed policy code published host proof';exit 1; }
printf '#!/bin/sh\nprintf "PASS: policy-new\\n"\n' > "$r/tests/policy-new-test.sh"
printf '#!/bin/sh\nprintf "PASS: policy-later\\n"\n' > "$r/tests/policy-later-test.sh"
printf '#!/bin/sh\nprintf "PASS: test-plan-later\\n"\n' > "$r/tests/test-plan-later-test.sh"
printf '#!/bin/sh\nprintf "PASS: release-plan\\n"\n' > "$r/tests/release-plan-test.sh"
printf '#!/bin/sh\nprintf "PASS: release-version\\n"\n' > "$r/tests/release-version-test.sh"
printf '#!/bin/sh\nprintf "PASS: release-inventory\\n"\n' > "$r/tests/release-inventory-test.sh"
printf '#!/bin/sh\nprintf "PASS: test-evidence-later\\n"\n' > "$r/tests/test-evidence-later-test.sh"
printf '#!/bin/sh\nprintf "PASS: lifecycle-preflight\\n"\n' > "$r/tests/lifecycle-preflight-test.sh"
cat > "$r/tests/shipyard-scaffold-test.sh" <<'SCAFFOLD'
#!/bin/sh
printf 'PASS: shipyard-scaffold\n'
SCAFFOLD
# spec: scripts/verify-policy-host.sh -- active tracked, portable fixtures join the enforcement profile catalog.
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "PASS: shared-registry-fixture\\n"\n' > "$r/tests/shared-registry-fixture-test.sh"
printf '#!/bin/sh\n# platform: macOS-only -- native fixture\nexit 1\n' > "$r/tests/host-only-fixture-test.sh"
printf 'shared-registry-fixture\toperation\tfixture\tformat.sh\ttyped\tnone\tfixture.md\timplemented\tcheck\truntime\tfixture\ttests/shared-registry-fixture-test.sh\n' >> "$r/scripts/policy/registry.tsv"
printf 'host-only-fixture\toperation\tfixture\tformat.sh\ttyped\tnone\tfixture.md\timplemented\tcheck\truntime\tfixture\ttests/host-only-fixture-test.sh\n' >> "$r/scripts/policy/registry.tsv"
# spec: .github/workflows/linux-host.yml -- the real Linux suites stay attached to the registry and run in strict Linux CI.
for suite in linux-arm64-link linux-arm64-sdk-libcxx linux-toolchain;do
 printf '#!/bin/sh\n# platform: host-agnostic\nexit 77\n' > "$r/tests/$suite-test.sh"
done
run 0 new-suites
awk -F '\t' '$1=="result" {n++;if($3!="pass")bad=1} END{exit bad || n!=10}' "$w/new-suites.report" || { echo 'FAIL: host profile omitted an enforcement suite family';exit 1; }
sh "$r/scripts/verify-policy-host.sh" --list --profile enforcement > "$w/catalog"
awk -F '\t' '$1=="result" {sub(/^host-/,"",$2);print $2}' "$w/new-suites.report" > "$w/reported"
cmp -s "$w/catalog" "$w/reported" || { echo 'FAIL: the runner and its published suite catalog diverged';exit 1; }
rm "$r/tests/policy-new-test.sh" "$r/tests/policy-later-test.sh" "$r/tests/test-plan-later-test.sh" "$r/tests/release-plan-test.sh" "$r/tests/release-version-test.sh" "$r/tests/release-inventory-test.sh" "$r/tests/test-evidence-later-test.sh" "$r/tests/lifecycle-preflight-test.sh" "$r/tests/shipyard-scaffold-test.sh"
rm "$r/tests/shared-registry-fixture-test.sh" "$r/tests/host-only-fixture-test.sh"
rm "$r/tests/linux-arm64-link-test.sh" "$r/tests/linux-arm64-sdk-libcxx-test.sh" "$r/tests/linux-toolchain-test.sh"
run 2 no-suites
# spec: scripts/run-repo-tests.sh -- use its normal isolated jobs for the selected policy host profile.
if command -v perl >/dev/null 2>&1;then
 POLICY_PROFILE_SYNC=$w/overlap
 export POLICY_PROFILE_SYNC
 mkdir "$POLICY_PROFILE_SYNC"
 for side in first second;do
  test_path=$r/tests/policy-$side-test.sh
  case "$side" in first)peer=second;;second)peer=first;;esac
  cat > "$test_path" <<SCRIPT
#!/bin/sh
: > "\$POLICY_PROFILE_SYNC/$side"
attempt=0
until [ -f "\$POLICY_PROFILE_SYNC/$peer" ];do
 attempt=\$((attempt+1))
 [ "\$attempt" -le 5 ] || exit 1
 sleep 1
done
printf 'PASS: policy-$side\n'
SCRIPT
 done
 # spec: scripts/verify-policy-host.sh -- the selected modes exclude this repository fixture.
 printf '#!/bin/sh\ntouch "%s/unselected"\nexit 1\n' "$POLICY_PROFILE_SYNC" > "$r/tests/unselected.sh"
 MAVERICKS_TEST_JOBS=2 run 0 parallel
 [ ! -e "$POLICY_PROFILE_SYNC/unselected" ]
 awk -F '\t' '$1=="result" {if($3!="pass")bad=1;print $4;n++} END{exit bad || n!=2}' "$w/parallel.report" > "$w/observed-order"
 printf 'policy-first\npolicy-second\n' > "$w/expected-order"
 cmp -s "$w/observed-order" "$w/expected-order"
fi
# spec: scripts/verify-policy-host.sh -- an installed fixture must retain the actual CMake provider when it clears its environment.
if real_cmake=$(command -v cmake);then
 mkdir "$w/launchers"
 cat > "$w/launchers/shipyard-cmake" <<SCRIPT
#!/bin/sh
exec "$real_cmake" "\$@"
SCRIPT
 chmod +x "$w/launchers/shipyard-cmake"
 cat > "$r/tests/policy-cmake-provider-test.sh" <<'SCRIPT'
#!/bin/sh
set -eu
selected=$(command -v cmake)
env -i PATH=/usr/bin:/bin "$selected" --version
printf 'PASS: policy-cmake-provider\n'
SCRIPT
 PATH="$w/launchers:$PATH" run 0 isolated-cmake-provider
 awk -F '\t' '$1=="result" && $2=="host-policy-cmake-provider" && $3=="pass" {n++} END{exit n!=1}' "$w/isolated-cmake-provider.report"
fi
# spec: scripts/lib/host-arch.sh -- unavailable Darwin hardware must not
#       produce a hardware identity inferred from the running shell.
mkdir "$w/fake-darwin"
cat > "$w/fake-darwin/uname" <<'SCRIPT'
#!/bin/sh
case "$1" in
  -s) printf '%s\n' Darwin ;;
  -r) printf '%s\n' 23.0.0 ;;
  -m) printf '%s\n' x86_64 ;;
  *) exit 2 ;;
esac
SCRIPT
cat > "$w/fake-darwin/sw_vers" <<'SCRIPT'
#!/bin/sh
printf '%s\n' 14.0
SCRIPT
chmod +x "$w/fake-darwin/uname" "$w/fake-darwin/sw_vers"
rm -f "$r/tests"/policy-*-test.sh
printf '#!/bin/sh\nprintf "PASS: policy-new\n"\n' > "$r/tests/policy-new-test.sh"
cat > "$r/scripts/lib/host-arch.sh" <<'SCRIPT'
mavergreen_host_arch() { printf '%s\n' x86_64; }
mavergreen_query_mach_hardware() { return 2; }
SCRIPT
PATH="$w/fake-darwin:$PATH" run 2 missing-darwin-hardware
[ ! -e "$w/missing-darwin-hardware.report" ] || { echo 'FAIL: unavailable Darwin hardware published host proof';exit 1; }
printf 'PASS: policy-host-profile\n'
