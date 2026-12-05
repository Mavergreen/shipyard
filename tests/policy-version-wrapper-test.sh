#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/version-wrapper.md -- build version entrypoints delegate to the installed helper and CMake consumes the shared resolver.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-version-wrapper-source.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/port
policy_fixture "$r"
mkdir "$r/build"
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
cat > "$w/wrapper" <<'SH'
#!/bin/sh
# platform: host-agnostic
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$SELF/.." && pwd)"; export MAVERICKS_ROOT
MAVERICKS_UPSTREAM_FILE="$MAVERICKS_ROOT/UPSTREAM_VERSION"; export MAVERICKS_UPSTREAM_FILE
. "$SELF/msc.sh"
exec sh "$SHIPYARD/version.sh" "$@"
SH
cp "$w/wrapper" "$r/build/version.sh"
printf '3.1.0\n' > "$r/UPSTREAM_VERSION"
cat > "$w/project" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(Port NONE)
find_package(MavericksShipyard REQUIRED)
#[=[
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" IGNORED)
]=]
message(STATUS "file(READ VERSION SAMPLE)")
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/UPSTREAM_VERSION" RAW_PIN LIMIT_COUNT 1)
mavericks_resolve_version(BUILD_VERSION)
CMAKE
cp "$w/project" "$r/CMakeLists.txt"

run() {
 expected=$1;location=$2;name=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/version-wrapper-source.sh" version-wrapper --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
 rm "$w/snapshot"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v expected="$expected" -v location="$location" '
  $1=="result" && $2=="version-wrapper" && $3==expected && ($4==location || index($4,location ":")==1){found++}
  END {exit found!=1}
 ' "$w/report" || { printf '%s\n' "FAIL: $name expected $expected at $location";cat "$w/report";exit 1; }
}
run pass build/version.sh shared-wrapper
run pass CMakeLists.txt shared-cmake-resolver
cat >> "$r/CMakeLists.txt" <<'CMAKE'
set(DERIVED_INPUT "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")
file(
  READ "${DERIVED_INPUT}"
  WRONG
)
CMAKE
run fail CMakeLists.txt aliased-direct-version
cp "$w/project" "$r/CMakeLists.txt"
cat >> "$r/CMakeLists.txt" <<'CMAKE'
function(mavericks_resolve_version out)
  set(${out} 3.1.0-mavericks.8 PARENT_SCOPE)
endfunction()
CMAKE
run fail CMakeLists.txt product-local-resolver
cp "$w/project" "$r/CMakeLists.txt"
sed 's/ "\$@"$/ auto/' "$w/wrapper" > "$r/build/version.sh"
run fail build/version.sh fixed-mode
sed '/^exec /i\
exit 0
' "$w/wrapper" > "$r/build/version.sh"
run blocked build/version.sh unreachable-handoff
sed 's@MAVERICKS_ROOT/UPSTREAM_VERSION@MAVERICKS_ROOT/other/UPSTREAM_VERSION@' "$w/wrapper" > "$r/build/version.sh"
run blocked build/version.sh redirected-root-pin
awk '/^MAVERICKS_UPSTREAM_FILE=/ {print "sh \"$SELF/derive-upstream-version.sh\" > /dev/null"} {print}' \
 "$w/wrapper" > "$r/build/version.sh"
cat > "$r/build/derive-upstream-version.sh" <<'SH'
#!/bin/sh
# platform: host-agnostic
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
value=$(cat "$ROOT/build/pin")
[ -n "$value" ] || {
  printf 'no upstream pin\n' >&2
  exit 1; }
printf '%s\n' "$value" > "$ROOT/UPSTREAM_VERSION"
SH
printf '9.8.7\n' > "$r/build/pin"
run pass build/version.sh tracked-root-pin-hook
[ "$(cat "$r/UPSTREAM_VERSION")" = 3.1.0 ]
sed 's@ROOT/UPSTREAM_VERSION@ROOT/elsewhere@' "$r/build/derive-upstream-version.sh" > "$w/wrong-writer"
cp "$w/wrong-writer" "$r/build/derive-upstream-version.sh"
run blocked build/version.sh unverified-root-pin-hook
rm "$r/build/derive-upstream-version.sh"
cp "$w/wrapper" "$r/build/version.sh"
git -C "$r" add -A
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/report" 2>"$w/error" || status=$?
[ "$status" = 0 ] || { cat "$w/error" "$w/report";exit 1; }
awk -F '\t' '$1=="result" && $2=="version-wrapper" && $3=="pass"{count++} END{exit count!=2}' "$w/report"
mkdir "$r/scripts"
cp "$here/CMakeLists.txt" "$here/MavericksShipyardConfig.cmake" "$here/MavericksVersion.cmake" "$r/"
cp "$here/scripts/resolve-version.sh" "$r/scripts/resolve-version.sh"
rm "$r/build/version.sh"
run pass CMakeLists.txt canonical-provider-bootstrap
run pass MavericksVersion.cmake canonical-provider-definition
mkdir "$r/consumer"
cp "$w/project" "$r/consumer/CMakeLists.txt"
printf '\nfile(STRINGS VERSION LOCAL_VERSION LIMIT_COUNT 1)\n' >> "$r/consumer/CMakeLists.txt"
run fail consumer/CMakeLists.txt nested-consumer-is-still-checked
rm "$r/scripts/resolve-version.sh"
run fail CMakeLists.txt provider-shaped-consumer
printf 'PASS: policy-version-wrapper\n'
