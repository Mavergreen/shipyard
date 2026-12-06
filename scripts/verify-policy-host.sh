#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-parity-test.sh and tests/policy-host-profile-test.sh -- complete discovered policy-host proof supplements the full repo gate.
set -eu
out=;profile=foundation;list=no
while [ $# -gt 0 ];do
 if [ "$1" = --list ];then list=yes;shift;continue;fi
 [ $# -ge 2 ] || { echo 'usage: verify-policy-host.sh [--profile foundation|enforcement] [--list | --out NEW_FILE]' >&2;exit 2; }
 case "$1" in
  --out)out=$2;case "$out" in /*);;*)out="$PWD/$out";;esac;;
  --profile)profile=$2;;
  *)exit 2;;
 esac
 shift 2
done
[ "$list" = no ] || [ -z "$out" ] || exit 2
suites='policy-registry policy-inventory-review policy-snapshot policy-check policy-decisions policy-report package-inputs policy-installed policy-parity deviations'
case "$profile" in
 foundation)profile_id=policy-host-verification/v1;;
 enforcement)
  profile_id=policy-host-enforcement/v2
  suites=discover;;
 *)echo 'policy-host: unsupported profile' >&2;exit 2;;
esac
[ -z "$out" ] || { [ ! -e "$out" ] && [ ! -L "$out" ]; } || exit 2
root="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-host.XXXXXX")"
finished=no
trap 'rc=$?; rm -rf "$w"; if [ "$finished" != yes ]; then exit 2; fi; exit "$rc"' EXIT
# spec: .github/workflows/linux-host.yml and tests/policy-host-profile-test.sh -- keep the common catalog comparable across hosts. These Linux toolchain suites are required separately by strict Linux CI, where exit 77 fails the gate.
strict_linux_fixture() {
 case "$1" in
  tests/linux-arm64-link-test.sh|tests/linux-arm64-sdk-libcxx-test.sh|tests/linux-toolchain-test.sh) return 0 ;;
  *) return 1 ;;
 esac
}
catalog() {
 if [ "$suites" != discover ];then printf '%s\n' $suites;return;fi
 git -C "$root" ls-files -- 'tests/policy-*-test.sh' 'tests/test-plan*-test.sh' 'tests/test-evidence*-test.sh' tests/release-plan-test.sh tests/release-version-test.sh tests/release-inventory-test.sh tests/lifecycle-preflight-test.sh tests/shipyard-scaffold-test.sh tests/prepare-product-sources-test.sh tests/source-provenance-test.sh tests/required-gate-native-test.sh tests/package-inputs-test.sh tests/deviations-test.sh tests/check-host-tools-test.sh tests/check-comments-test.sh > "$w/catalog" || exit 2
 # spec: tests/policy-host-profile-test.sh -- discover portable shell fixtures explicitly attached to active rules.
 git -C "$root" ls-files -- 'tests/*-test.sh' > "$w/tracked-shell" || exit 2
 awk -F '\t' '
  FILENAME==ARGV[1] {
   if($8=="implemented" && $12~/^tests\/[a-z][a-z0-9-]*-test[.]sh$/)fixture[$12]=1
   next
  }
  FILENAME==ARGV[2] {selected[$0]=1;next}
  $0 in fixture && !($0 in selected) {print}
 ' "$root/scripts/policy/registry.tsv" "$w/catalog" "$w/tracked-shell" > "$w/registry-fixtures" || exit 2
 while IFS= read -r test_path;do
  [ -f "$root/$test_path" ] && [ ! -L "$root/$test_path" ] || exit 2
  if strict_linux_fixture "$test_path";then continue;fi
  platform=$(sh "$root/scripts/host-of.sh" "$root/$test_path") || exit 2
  [ "$platform" != host-agnostic ] || printf '%s\n' "$test_path" >> "$w/catalog"
 done < "$w/registry-fixtures"
 awk '
  {if($0!~/^tests\/[a-z][a-z0-9-]*-test[.]sh$/)exit 2;sub(/^tests\//, "");sub(/-test[.]sh$/, "");print}
 ' "$w/catalog" > "$w/suites" || exit 2
 [ -s "$w/suites" ] || { echo 'policy-host: no enforcement suites discovered' >&2;exit 2; }
 LC_ALL=C sort -u "$w/suites"
}
if [ "$list" = yes ];then catalog;finished=yes;exit 0;fi
git -C "$root" status --porcelain --untracked-files=normal > "$w/status" || exit 2
[ ! -s "$w/status" ] || { echo 'policy-host: commit source changes before host verification' >&2; exit 2; }
commit="$(git -C "$root" rev-parse HEAD)"
# spec: tests/policy-host-profile-test.sh -- preserve source repository identity without the local clone transport.
origin_status=0
repository=$(sh "$root/scripts/policy/git-read.sh" "$root" github-repository) || origin_status=$?
git clone --quiet --no-checkout --no-hardlinks "$root" "$w/source" || exit 2
git -C "$w/source" checkout --quiet --detach "$commit" || exit 2
case "$origin_status" in
 0) git -C "$w/source" remote set-url origin "https://github.com/$repository" || exit 2;;
 1) git -C "$w/source" remote remove origin || exit 2;;
 *) printf '%s\n' 'policy-host: source repository identity is unavailable; use a literal GitHub origin or an origin-free checkout' >&2;exit 2;;
esac
root=$w/source
suites=$(catalog) || exit 2
format=$root/scripts/policy/format.sh
field() { printf '%s' "$1" | sh "$format" encode; }
identity() { printf 'identity\t%s\t' "$1" >> "$w/report"; field "$2" >> "$w/report"; printf '\n' >> "$w/report"; }
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
identity profile "$profile_id"
identity commit "$commit"
identity tree "$(git -C "$root" rev-parse HEAD^{tree})"
identity registry-sha256 "$(shasum -a 256 "$root/scripts/policy/registry.tsv" | awk '{print $1}')"
policy_code=$(sh "$root/scripts/policy/code-digest.sh") || exit 2
identity policy-code-sha256 "$policy_code"
os="$(uname -s)"
identity os "$os"
identity kernel "$(uname -r)"
identity process-arch "$(uname -m)"
case "$os" in
  Darwin)
    # platform: guarded macOS-only call -- Darwin branch
    identity os-version "$(sw_vers -productVersion)"
    unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL
    . "$root/scripts/lib/host-arch.sh"
    hardware=$(mavergreen_query_mach_hardware /usr/sbin/sysctl) || exit 2
    identity hardware-arch "$hardware" ;;
  *) identity os-version "$(uname -r)"; identity hardware-arch "$(uname -m)" ;;
esac
cmake_provider=
# spec: tests/policy-host-profile-test.sh -- CMake fixtures copy or run the selected binary after clearing their environment.
printf '%s\n' 'file(WRITE "${CMAKE_CURRENT_LIST_DIR}/cmake-command" "${CMAKE_COMMAND}\n")' > "$w/cmake-provider.cmake"
for candidate in shipyard-cmake cmake;do
 entry=$(command -v "$candidate") || continue
 rm -f "$w/cmake-command"
 "$entry" -P "$w/cmake-provider.cmake" > "$w/cmake-provider.log" 2>&1 || continue
 [ -s "$w/cmake-command" ] && IFS= read -r binary < "$w/cmake-command" || continue
 case "$binary" in /*/cmake);;*)continue;;esac
 [ -x "$binary" ] && [ ! -d "$binary" ] || continue
 cmake_provider=$binary
 break
done
if [ -n "$cmake_provider" ] && [ "$cmake_provider" != "$(command -v cmake || :)" ];then
 mkdir "$w/bin"
 ln -s "$cmake_provider" "$w/bin/cmake"
 PATH="$w/bin:$PATH";export PATH
fi
# spec: tests/policy-host-profile-test.sh -- run the exact catalog through the same process scheduler as CI.
mkdir "$w/batch"
printf '%s\n' $suites > "$w/catalog"
if [ -z "$cmake_provider" ];then
  awk '$0!="policy-installed"' "$w/catalog" > "$w/execution-catalog"
else
  cp "$w/catalog" "$w/execution-catalog"
fi
if [ -s "$w/execution-catalog" ];then
  (cd "$root" && sh scripts/run-repo-tests.sh --profile-results "$w/execution-catalog" "$w/batch") || exit 2
fi
status=0
for suite in $suites; do
  if [ "$suite" = policy-installed ] && [ -z "$cmake_provider" ]; then
    rc=2;log=$w/missing-cmake.log
    echo 'CMake is required for the installed-policy fixture' > "$log"
  else
    log=$w/batch/logs/$suite.log
    rc=$(awk -F '\t' -v suite="$suite" '$1==suite {print $2;found++} END{exit found!=1}' "$w/batch/results.tsv") || exit 2
    [ -f "$log" ] || exit 2
  fi
  # spec: tests/policy-host-profile-test.sh -- a PASS marker cannot hide shell death or a required TAP skip.
  if [ "$rc" = 0 ];then
    classifier_status=0
    classification=$(sh "$root/scripts/run-repo-tests.sh" --classify "tests/$suite-test.sh" 0 "$log") || classifier_status=$?
    case "$classifier_status:$classification" in 0:pass);;0:fail)rc=1;;*)rc=2;;esac
  fi
  verdict=blocked
  case "$rc" in
    0) if grep -E "^PASS: $suite( |$)" "$log" > /dev/null; then verdict=pass; else rc=2; fi ;;
    1) verdict=fail ;;
    *) rc=2 ;;
  esac
  [ "$rc" != 2 ] || status=2
  if [ "$rc" = 1 ] && [ "$status" = 0 ]; then status=1; fi
  printf '%s: %s\n' "$suite" "$verdict" >&2
  if [ "$verdict" != pass ]; then cat "$log" >&2; fi
  printf 'result\thost-%s\t%s\t%s\t' "$suite" "$verdict" "$suite" >> "$w/report"
  field "fixture exit $rc; complete PASS marker required" >> "$w/report"
  printf '\trun this suite on the identified host\n' >> "$w/report"
done
[ "$policy_code" = "$(sh "$root/scripts/policy/code-digest.sh")" ] || { echo 'policy-host: policy code changed during verification' >&2;exit 2; }
count="$(awk 'END {print NR-1}' "$w/report")"
printf 'end\t%s\n' "$count" >> "$w/report"
sh "$format" validate "$w/report" || exit 2
if [ -n "$out" ]; then
  publication="$(mktemp "$out.tmp.XXXXXX")" || exit 2
  if ! cp "$w/report" "$publication" || ! mv -n "$publication" "$out"; then rm -f "$publication"; exit 2; fi
  [ ! -e "$publication" ] || { rm -f "$publication"; exit 2; }
else cat "$w/report"; fi
finished=yes
exit "$status"
