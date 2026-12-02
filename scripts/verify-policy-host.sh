#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-parity-test.sh -- focused host proof supplements the full conventions gate.
set -eu
out=;profile=foundation
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || { echo 'usage: verify-policy-host.sh [--profile foundation|enforcement] [--out NEW_FILE]' >&2;exit 2; }
 case "$1" in
  --out)out=$2;case "$out" in /*);;*)out="$PWD/$out";;esac;;
  --profile)profile=$2;;
  *)exit 2;;
 esac
 shift 2
done
suites='policy-registry policy-inventory-review policy-snapshot policy-check policy-decisions policy-report package-inputs policy-installed policy-parity deviations'
case "$profile" in
 foundation)profile_id=policy-host-verification/v1;;
 enforcement)
  profile_id=policy-host-enforcement/v1
  suites="$suites policy-source-inputs policy-tree-snapshot prepare-product-sources source-provenance policy-prepared-sources policy-ownership test-plan test-plan-tools test-plan-artifact test-plan-source test-plan-ctest test-plan-exemptions policy-json-reader policy-workflow-reader policy-workflow-scalars policy-workflow-globs policy-workflow-applicable policy-workflow-corpus policy-workflow-expressions policy-workflow-events";;
 *)echo 'policy-host: unsupported profile' >&2;exit 2;;
esac
[ -z "$out" ] || { [ ! -e "$out" ] && [ ! -L "$out" ]; } || exit 2
root="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-host.XXXXXX")"
finished=no
trap 'rc=$?; rm -rf "$w"; if [ "$finished" != yes ]; then exit 2; fi; exit "$rc"' EXIT
git -C "$root" status --porcelain --untracked-files=normal > "$w/status" || exit 2
[ ! -s "$w/status" ] || { echo 'policy-host: commit source changes before host verification' >&2; exit 2; }
commit="$(git -C "$root" rev-parse HEAD)"
git clone --quiet --no-checkout --no-hardlinks "$root" "$w/source" || exit 2
git -C "$w/source" checkout --quiet --detach "$commit" || exit 2
root=$w/source
format=$root/scripts/policy/format.sh
field() { printf '%s' "$1" | sh "$format" encode; }
identity() { printf 'identity\t%s\t' "$1" >> "$w/report"; field "$2" >> "$w/report"; printf '\n' >> "$w/report"; }
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
identity profile "$profile_id"
identity commit "$commit"
identity tree "$(git -C "$root" rev-parse HEAD^{tree})"
identity registry-sha256 "$(shasum -a 256 "$root/scripts/policy/registry.tsv" | awk '{print $1}')"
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
    identity hardware-arch "$(mavergreen_host_arch)" ;;
  *) identity os-version "$(uname -r)"; identity hardware-arch "$(uname -m)" ;;
esac
cmake_provider=
for candidate in shipyard-cmake cmake; do
  if command -v "$candidate" > /dev/null 2>&1; then cmake_provider="$(command -v "$candidate")"; break; fi
done
if [ -n "$cmake_provider" ]; then
  mkdir "$w/bin"
  printf '#!/bin/sh\nexec "$POLICY_HOST_CMAKE" "$@"\n' > "$w/bin/cmake"
  chmod +x "$w/bin/cmake"
  POLICY_HOST_CMAKE=$cmake_provider; export POLICY_HOST_CMAKE
  PATH="$w/bin:$PATH"; export PATH
fi
status=0
for suite in $suites; do
  rc=0
  if [ "$suite" = policy-installed ] && [ -z "$cmake_provider" ]; then
    rc=2; echo 'CMake is required for the installed-policy fixture' > "$w/log"
  else
    (cd "$root" && sh "tests/$suite-test.sh") > "$w/log" 2>&1 || rc=$?
  fi
  verdict=blocked
  case "$rc" in
    0) if grep -E "^PASS: $suite( |$)" "$w/log" > /dev/null; then verdict=pass; else rc=2; fi ;;
    1) verdict=fail ;;
    *) rc=2 ;;
  esac
  [ "$rc" != 2 ] || status=2
  if [ "$rc" = 1 ] && [ "$status" = 0 ]; then status=1; fi
  printf '%s: %s\n' "$suite" "$verdict" >&2
  if [ "$verdict" != pass ]; then cat "$w/log" >&2; fi
  printf 'result\thost-%s\t%s\t%s\t' "$suite" "$verdict" "$suite" >> "$w/report"
  field "fixture exit $rc; complete PASS marker required" >> "$w/report"
  printf '\trun this suite on the identified host\n' >> "$w/report"
done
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
