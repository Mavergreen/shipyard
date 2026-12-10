#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
# spec: scripts/conventions-grandfathered -- one "<check> <repo> <job|path>" per line, sorted, no
#       duplicates, naming a repo of the org; each runner conversion or packager move deletes its
#       lines, so the per-check count may only go down. mavergreen-fleet check reads every kind.
GF="$here/../scripts/conventions-grandfathered"
MAX_MACOS_RUNNER=1
MAX_PACKAGER=6
MAX_ARTIFACT_CONFORMANCE=0
MAX_MODERN_SMOKE=6
MAX_CXXABI=2
MAX_STANDALONE=32
MAX_LINUX_GATE=1
MAX_UNCHECKED_SUBSHELL=148
MAX_SDK_NAMES=4
MAX_UPSTREAM_LITERAL=21
MAX_TESTS_ENUMERATED=8
MAX_APPLE_CLANG=18
MAX_CLONE_PINNED=0
MAX_RELEASE_DECISION=6
[ -f "$GF" ] || { echo "FAIL: scripts/conventions-grandfathered is missing"; exit 1; }
LC_ALL=C sort -c "$GF" 2>/dev/null || { echo "FAIL: scripts/conventions-grandfathered is not sorted"; exit 1; }
[ -z "$(LC_ALL=C sort "$GF" | uniq -d)" ] || { echo "FAIL: scripts/conventions-grandfathered has duplicate lines"; exit 1; }
grep -qx 'standalone drydock drydock' "$GF" && { echo "FAIL: drydock ships its standalone archive, so it has no standalone line"; exit 1; }
while read -r c r k extra; do
  [ -n "$k" ] && [ -z "$extra" ] || { echo "FAIL: conventions-grandfathered line is not '<check> <repo> <job|path>': $c $r $k $extra"; exit 1; }
  case "$c" in macos-runner|packager|artifact-conformance|modern-smoke|cxxabi|standalone|linux-gate|unchecked-subshell|sdk-names|upstream-literal|tests-enumerated|apple-clang|clone-pinned|release-decision) ;; *) echo "FAIL: conventions-grandfathered names an unknown check: $c"; exit 1 ;; esac
  case "$c:$k" in
    macos-runner:*.yml:*|macos-runner:*.yaml:*|linux-gate:*.yml:*|linux-gate:*.yaml:*|packager:*|artifact-conformance:*|unchecked-subshell:*|sdk-names:*|upstream-literal:*|apple-clang:*|clone-pinned:*|tests-enumerated:.github/workflows/*|release-decision:.github/workflows/*|modern-smoke:release.yml:modern-smoke|cxxabi:usr/local/mavergreen/*|cxxabi:Applications/*|cxxabi:Library/*) ;;
    standalone:*) [ "$(sh "$here/../scripts/product-name.sh" repo "$k" 2>/dev/null)" = "$r" ] \
                    || { echo "FAIL: conventions-grandfathered standalone line names $k, which scripts/product-names does not register to $r: $c $r $k"; exit 1; } ;;
    *) echo "FAIL: conventions-grandfathered key is not <workflow file>:<job> (macos-runner, linux-gate), a workflow's path (tests-enumerated, release-decision), release.yml:modern-smoke (modern-smoke), an installed path (cxxabi), a short name of the repo (standalone) or a path: $c $r $k"; exit 1 ;;
  esac
done < "$GF"
count() { awk -v c="$1" '$1 == c { n++ } END { print n + 0 }' "$GF"; }
for pair in "macos-runner:$MAX_MACOS_RUNNER" "packager:$MAX_PACKAGER" "artifact-conformance:$MAX_ARTIFACT_CONFORMANCE" "modern-smoke:$MAX_MODERN_SMOKE" "cxxabi:$MAX_CXXABI" "standalone:$MAX_STANDALONE" "linux-gate:$MAX_LINUX_GATE" "unchecked-subshell:$MAX_UNCHECKED_SUBSHELL" "sdk-names:$MAX_SDK_NAMES" "upstream-literal:$MAX_UPSTREAM_LITERAL" "tests-enumerated:$MAX_TESTS_ENUMERATED" "apple-clang:$MAX_APPLE_CLANG" "clone-pinned:$MAX_CLONE_PINNED" "release-decision:$MAX_RELEASE_DECISION"; do
  c="${pair%%:*}"; max="${pair#*:}"; n="$(count "$c")"
  [ "$n" -le "$max" ] || { echo "FAIL: conventions-grandfathered has $n $c lines; the ceiling is $max and may only go down"; exit 1; }
done

echo "PASS: conventions-grandfathered"
