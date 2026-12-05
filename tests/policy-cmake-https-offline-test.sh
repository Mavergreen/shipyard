#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/product-commands.sh -- classify HTTPS fetches by their CMake argument position.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-cmake-offline.XXXXXX"); trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
r=$w/product
mkdir "$r/cmake" "$r/tests"
cat > "$r/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.15)
project(offline LANGUAGES NONE)
#[=[
file(DOWNLOAD https://example.invalid/archive output)
]=]
message("file(DOWNLOAD https://example.invalid/example output)")
file(READ "https://example.invalid/documentation" out)
fetchcontent_declare(source SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/dep")
fetchcontent_declare(local URL file:///private/tmp/source.tar.gz)
CMAKE
printf '%s\n' 'file(DOWNLOAD https://example.invalid/fixture output)' > "$r/tests/script.cmake"
run() {
  expected_rc=$1; expected_result=$2; expected_path=$3
  git -C "$r" add -A
  rc=0
  sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
  if [ "$rc" != "$expected_rc" ] || ! awk -F '\t' -v outcome="$expected_result" -v path="$expected_path" '
    $1=="result" && $2=="cmake-https-offline" && $3==outcome && $4==path {count++}
    END{exit count!=1}
  ' "$w/report"; then
    awk -F '\t' '$1=="result" && ($2=="cmake-https-offline" || $3~/^(blocked|fail)$/)' "$w/report"
    cat "$w/error"
    printf 'FAIL: expected %s for %s with status %s, got %s\n' "$expected_result" "$expected_path" "$expected_rc" "$rc"
    exit 1
  fi
}
run 0 pass .
cat > "$r/cmake/online.cmake" <<'CMAKE'
FiLe(
  DOWNLOAD
    [=[https://example.invalid/source.tar.gz]=]
    /tmp/output
)
fetchcontent_declare(lib URL "/tmp/primary" "HTTPS://example.invalid/mirror")
fetchcontent_populate(dep GIT_REPOSITORY https://example.invalid/dep.git)
CMAKE
run 1 fail cmake/online.cmake
grep -qF 'file(DOWNLOAD), FetchContent_Declare(URL), FetchContent_Populate(GIT_REPOSITORY)' "$w/report"
git -C "$r" rm -qf cmake/online.cmake
mkdir -p "$r/cmake"
printf '%s\n' 'file(DOWNLOAD "${SOURCE_ENDPOINT}" /tmp/output)' > "$r/cmake/unknown.cmake"
run 2 blocked cmake/unknown.cmake
git -C "$r" rm -qf cmake/unknown.cmake
printf 'PASS: policy-cmake-https-offline\n'
