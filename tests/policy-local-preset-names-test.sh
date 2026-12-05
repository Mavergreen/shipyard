#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/local-preset-names.sh -- allow legitimate private CMake presets while refusing a shared name in the same category.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
cmake_tool=$(command -v cmake) || { echo 'SKIP: no cmake' >&2;exit 77; }
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-local-preset-names.XXXXXX");trap 'rm -rf "$w"' EXIT
root=$w/project
mkdir "$root"
printf 'message(FATAL_ERROR "a preset listing must not configure")\n' > "$root/CMakeLists.txt"
run() {
 want=$1;name=$2;verdict=$3;rc=0
 sh "$here/scripts/policy/rules/local-preset-names.sh" --root "$root" --cmake "$cmake_tool" --out "$w/$name.report" || rc=$?
 [ "$rc" = "$want" ] || { [ ! -f "$w/$name.report" ] || cat "$w/$name.report";echo "FAIL: $name returned $rc expected $want";exit 1; }
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="preset-name-unique" && $3==want {n++} END{exit n!=1}' "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 [ ! -e "$root/CMakeCache.txt" ]
}
run 0 absent not-applicable
cat > "$root/shared.json" <<'JSON'
{"version":6,"configurePresets":[{"name":"shared","generator":"Ninja","binaryDir":"${sourceDir}/scratch"}]}
JSON
cat > "$root/CMakePresets.json" <<'JSON'
{"version":6,"include":["shared.json"],"buildPresets":[{"name":"shared","configurePreset":"shared"}]}
JSON
run 0 shared-and-build-names pass
cat > "$root/CMakeUserPresets.json" <<'JSON'
{"version":6,"configurePresets":[{"name":"private-local","inherits":"shared"}]}
JSON
run 0 private-inheritance pass
grep -q 'private-local' "$w/private-inheritance.report" && exit 1
cat > "$root/CMakeUserPresets.json" <<'JSON'
{"version":6,"configurePresets":[{"name":"shared","inherits":"shared"}]}
JSON
run 1 duplicate-from-include fail
cat > "$root/CMakeUserPresets.json" <<'JSON'
{"version":6,"buildPresets":[{"name":"shared","configurePreset":"shared"}]}
JSON
run 1 duplicate-build-preset fail
installed=$w/installed/shipyard
runtime=$installed/share/cmake/MavericksShipyard/scripts/policy
mkdir -p "$installed/bin" "$runtime" "$w/installed/cmake/bin"
launcher=$installed/bin/shipyard-cmake
cp "$here/scripts/shipyard-launcher.sh" "$launcher"
cp "$here/scripts/policy/build-root-default.sh" "$runtime/"
chmod +x "$launcher"
native_tool=$cmake_tool
# spec: scripts/shipyard-launcher.sh -- resolve the paired preset reader from the staged installation on either host.
case "$native_tool" in
 /*) ln -s "$native_tool" "$w/installed/cmake/bin/cmake";;
 *) echo 'FAIL: cmake did not resolve to an executable path' >&2;exit 1;;
esac
cmake_tool=$launcher
run 1 launcher-duplicate fail
cmake_tool=$native_tool
printf '{unreadable\n' > "$root/CMakeUserPresets.json"
run 2 malformed blocked
printf 'PASS: policy-local-preset-names\n'
