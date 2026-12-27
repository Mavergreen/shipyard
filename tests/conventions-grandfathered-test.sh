#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
# spec: scripts/conventions-grandfathered -- one "<check> <repo> <job|path>" per line, sorted, no
#       duplicates, naming a repo of the org; each runner conversion or packager move deletes its
#       lines, so the per-check count may only go down. mavergreen-fleet check reads every kind.
GF="$here/../scripts/conventions-grandfathered"
MAX_MACOS_RUNNER=0
MAX_PACKAGER=1
MAX_ARTIFACT_CONFORMANCE=0
MAX_MODERN_SMOKE=4
MAX_CXXABI=1
MAX_LIBCXX_BOUNDARY=2
MAX_STANDALONE=20
MAX_LINUX_GATE=1
MAX_UNCHECKED_SUBSHELL=122
MAX_SDK_NAMES=4
MAX_UPSTREAM_LITERAL=13
MAX_TESTS_ENUMERATED=8
MAX_APPLE_CLANG=18
MAX_CLONE_PINNED=0
MAX_RELEASE_DECISION=0
MAX_DEVIATIONS_VALID=31
MAX_LINUX_GATE_RUNS_NOTES=4
MAX_CHECKOUT_FULL_HISTORY=0
MAX_UPSTREAM_FILE_BOTH_PLACES=0
MAX_STATE_RECORDED_BEFORE_APPCAST=0
MAX_STATE_RECORDED=0
MAX_RENOVATE_EXTRACT_LITERAL=2
MAX_HOOK_NO_EXIT=3
MAX_HOOK_ROOT_GUARD=1
MAX_NO_HANDWRITTEN_REQUIRES=0
MAX_VM_HAND_LIST=3
MAX_MACOS_LONG=2
MAX_MACOS_UNSCOPED=1
MAX_JOB_NAME=47
MAX_TRUST_LINE=7
MAX_MACHO_LINKAGE=15
MAX_VERSION_CHECK_IF_MERGED=52
MAX_RETRY_RELEASE_CALLED=6
MAX_RETRY_INPUTS=2
MAX_PUBLISH_NEEDS_ON_PR=71
MAX_PUBLISH_CONFORMANCE=1
MAX_VERSION_CHECK_AS_MAIN_VERSION=0
MAX_RENOVATE_RUNS_ONCE=5
MAX_SKIPPED_NEED=0
MAX_ON_HOST=10
MAX_HOST_ARCHIVE=6
[ -f "$GF" ] || { echo "FAIL: scripts/conventions-grandfathered is missing"; exit 1; }
LC_ALL=C sort -c "$GF" 2>/dev/null || { echo "FAIL: scripts/conventions-grandfathered is not sorted"; exit 1; }
[ -z "$(LC_ALL=C sort "$GF" | uniq -d)" ] || { echo "FAIL: scripts/conventions-grandfathered has duplicate lines"; exit 1; }
grep -qx 'standalone drydock drydock' "$GF" && { echo "FAIL: drydock ships its standalone archive, so it has no standalone line"; exit 1; }
while read -r c r k extra; do
  [ -n "$k" ] && [ -z "$extra" ] || { echo "FAIL: conventions-grandfathered line is not '<check> <repo> <job|path>': $c $r $k $extra"; exit 1; }
  case "$c" in macos-runner|packager|publish-conformance|artifact-conformance|modern-smoke|cxxabi|libcxx-boundary|standalone|linux-gate|unchecked-subshell|sdk-names|upstream-literal|tests-enumerated|apple-clang|clone-pinned|release-decision|deviations-valid|linux-gate-runs-notes|checkout-full-history|upstream-file-both-places|state-recorded-before-appcast|state-recorded|renovate-extract-literal|hook-no-exit|hook-root-guard|no-handwritten-requires|vm-hand-list|macos-long|macos-unscoped|job-name|trust-line|macho-linkage|version-check-if-merged|version-check-as-main-version|renovate-runs-once|retry-release-called|retry-inputs|publish-needs-on-pr|skipped-need|host-archive|on-host) ;; *) echo "FAIL: conventions-grandfathered names an unknown check: $c"; exit 1 ;; esac
  case "$c:$k" in
    macos-runner:*.yml:*|macos-runner:*.yaml:*|linux-gate:*.yml:*|linux-gate:*.yaml:*|packager:*|artifact-conformance:*|unchecked-subshell:*|sdk-names:*|upstream-literal:*|apple-clang:*|clone-pinned:*|tests-enumerated:.github/workflows/*|release-decision:.github/workflows/*|version-check-if-merged:.github/workflows/*|version-check-as-main-version:.github/workflows/*|renovate-runs-once:.github/workflows/*|publish-conformance:.github/workflows/*|retry-release-called:.github/workflows/*|retry-inputs:.github/workflows/*|modern-smoke:release.yml:modern-smoke|cxxabi:usr/local/mavergreen/*|cxxabi:Applications/*|cxxabi:Library/*|libcxx-boundary:B:usr/local/mavergreen/*|libcxx-boundary:B:Applications/*|libcxx-boundary:B:Library/*|libcxx-boundary:A-stateless:usr/local/mavergreen/*|libcxx-boundary:A-stateless:Applications/*|libcxx-boundary:A-stateless:Library/*) ;;
    linux-gate-runs-notes:*.yml:*|linux-gate-runs-notes:*.yaml:*|checkout-full-history:*.yml:*|checkout-full-history:*.yaml:*) ;;
    upstream-file-both-places:.github/workflows/*|state-recorded-before-appcast:.github/workflows/*|state-recorded:.github/workflows/*) ;;
    renovate-extract-literal:*renovate.json|renovate-extract-literal:*renovate.json5|renovate-extract-literal:*.renovaterc*) ;;
    hook-no-exit:*|hook-root-guard:*|no-handwritten-requires:*) ;;
    vm-hand-list:.github/workflows/*|macos-long:*.yml:*|macos-unscoped:*.yml:*|job-name:*.yml:*|job-name:*.yaml:*) ;;
    trust-line:INGREDIENTS.md) ;;
    publish-needs-on-pr:*) case "$k" in *[!A-Za-z0-9_-]*) echo "FAIL: conventions-grandfathered publish-needs-on-pr key is not a job name: $c $r $k"; exit 1 ;; esac ;;
    skipped-need:*) printf '%s\n' "$k" | grep -Eqx '[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+' \
                      || { echo "FAIL: conventions-grandfathered skipped-need key is not <job>.<need>: $c $r $k"; exit 1; } ;;
    macho-linkage:usr/local/mavergreen/*|macho-linkage:Applications/*|macho-linkage:Library/*) ;;
    on-host:*) printf '%s\n' "$k" | grep -Eqx '(linux|freebsd|netbsd|openbsd)-(x86_64|arm64|riscv64)' \
                 || { echo "FAIL: conventions-grandfathered on-host key is not <os>-<arch>: $c $r $k"; exit 1; } ;;
    host-archive:*) printf '%s\n' "$k" | grep -Eqx '[a-z0-9][a-z0-9-]*-(linux|freebsd|netbsd|openbsd|darwin)-[a-z0-9_]+' \
                      || { echo "FAIL: conventions-grandfathered host-archive key is not <short>-<os>-<arch>: $c $r $k"; exit 1; } ;;
    deviations-valid:*) case "$k" in *[!a-z0-9-]*) echo "FAIL: conventions-grandfathered deviations-valid key is not a deviation name: $c $r $k"; exit 1 ;; esac ;;
    standalone:*) [ "$(sh "$here/../scripts/product-name.sh" repo "$k" 2>/dev/null)" = "$r" ] \
                    || { echo "FAIL: conventions-grandfathered standalone line names $k, which scripts/product-names does not register to $r: $c $r $k"; exit 1; } ;;
    *) echo "FAIL: conventions-grandfathered key is not <workflow file>:<job> (macos-runner, linux-gate, linux-gate-runs-notes, checkout-full-history, macos-long, macos-unscoped, job-name), a workflow's path (vm-hand-list, tests-enumerated, release-decision, version-check-if-merged, version-check-as-main-version, renovate-runs-once, retry-release-called, retry-inputs, upstream-file-both-places, state-recorded-before-appcast, state-recorded), a Renovate config (renovate-extract-literal), a deviation name (deviations-valid), a job name (publish-needs-on-pr), <job>.<need> (skipped-need), release.yml:modern-smoke (modern-smoke), an installed path (cxxabi, macho-linkage), B: or A-stateless: and an installed path (libcxx-boundary), a short name of the repo (standalone), <short>-<os>-<arch> (host-archive), <os>-<arch> (on-host) or a path: $c $r $k"; exit 1 ;;
  esac
done < "$GF"
count() { awk -v c="$1" '$1 == c { n++ } END { print n + 0 }' "$GF"; }
for pair in "macos-runner:$MAX_MACOS_RUNNER" "packager:$MAX_PACKAGER" "artifact-conformance:$MAX_ARTIFACT_CONFORMANCE" "modern-smoke:$MAX_MODERN_SMOKE" "cxxabi:$MAX_CXXABI" "libcxx-boundary:$MAX_LIBCXX_BOUNDARY" "standalone:$MAX_STANDALONE" "linux-gate:$MAX_LINUX_GATE" "unchecked-subshell:$MAX_UNCHECKED_SUBSHELL" "sdk-names:$MAX_SDK_NAMES" "upstream-literal:$MAX_UPSTREAM_LITERAL" "tests-enumerated:$MAX_TESTS_ENUMERATED" "apple-clang:$MAX_APPLE_CLANG" "clone-pinned:$MAX_CLONE_PINNED" "release-decision:$MAX_RELEASE_DECISION" "deviations-valid:$MAX_DEVIATIONS_VALID" "linux-gate-runs-notes:$MAX_LINUX_GATE_RUNS_NOTES" "checkout-full-history:$MAX_CHECKOUT_FULL_HISTORY" "upstream-file-both-places:$MAX_UPSTREAM_FILE_BOTH_PLACES" "state-recorded-before-appcast:$MAX_STATE_RECORDED_BEFORE_APPCAST" "state-recorded:$MAX_STATE_RECORDED" "renovate-extract-literal:$MAX_RENOVATE_EXTRACT_LITERAL" "hook-no-exit:$MAX_HOOK_NO_EXIT" "hook-root-guard:$MAX_HOOK_ROOT_GUARD" "no-handwritten-requires:$MAX_NO_HANDWRITTEN_REQUIRES" "vm-hand-list:$MAX_VM_HAND_LIST" "macos-long:$MAX_MACOS_LONG" "macos-unscoped:$MAX_MACOS_UNSCOPED" "job-name:$MAX_JOB_NAME" "trust-line:$MAX_TRUST_LINE" "macho-linkage:$MAX_MACHO_LINKAGE" "version-check-if-merged:$MAX_VERSION_CHECK_IF_MERGED" "version-check-as-main-version:$MAX_VERSION_CHECK_AS_MAIN_VERSION" "renovate-runs-once:$MAX_RENOVATE_RUNS_ONCE" "retry-release-called:$MAX_RETRY_RELEASE_CALLED" "retry-inputs:$MAX_RETRY_INPUTS" "publish-needs-on-pr:$MAX_PUBLISH_NEEDS_ON_PR" "publish-conformance:$MAX_PUBLISH_CONFORMANCE" "skipped-need:$MAX_SKIPPED_NEED" "host-archive:$MAX_HOST_ARCHIVE" "on-host:$MAX_ON_HOST"; do
  c="${pair%%:*}"; max="${pair#*:}"; n="$(count "$c")"
  [ "$n" -le "$max" ] || { echo "FAIL: conventions-grandfathered has $n $c lines; the ceiling is $max and may only go down"; exit 1; }
done

echo "PASS: conventions-grandfathered"
