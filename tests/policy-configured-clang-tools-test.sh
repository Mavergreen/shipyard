#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/configured-clang-tools.sh -- check CMake's selected compiler and LLVM companion paths from the exact pinned prefix.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/configured-clang-tools.XXXXXX")
trap 'rm -rf "$w"' EXIT
prefix=$w/clang22
mkdir -p "$prefix/bin"
cat > "$prefix/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>clang22</string>
<key>identifier</key><string>dev.mavergreen.clang.clang22</string>
<key>version</key><string>22.1.8-mavericks.37</string>
</dict></plist>
PLIST
printf '22.1.8-mavericks.37\n' > "$w/version"
for tool in clang clang++ llvm-ar llvm-ranlib llvm-nm llvm-strip llvm-install-name-tool;do
 printf '#!/bin/sh\nexit 99\n' > "$prefix/bin/$tool"
 chmod 755 "$prefix/bin/$tool"
done
cat > "$w/original" <<CACHE
CMAKE_C_COMPILER:FILEPATH=$prefix/bin/clang
CMAKE_CXX_COMPILER:FILEPATH=$prefix/bin/clang++
CMAKE_AR:FILEPATH=$prefix/bin/llvm-ar
CMAKE_RANLIB:FILEPATH=$prefix/bin/llvm-ranlib
CMAKE_NM:FILEPATH=$prefix/bin/llvm-nm
CMAKE_STRIP:FILEPATH=$prefix/bin/llvm-strip
CMAKE_INSTALL_NAME_TOOL:FILEPATH=$prefix/bin/llvm-install-name-tool
CACHE
cp "$w/original" "$w/CMakeCache.txt"
run() {
 expected=$1;status=0
 sh "$SELF/scripts/policy/configured-clang-tools.sh" "$w/version" "$prefix" "$w/CMakeCache.txt" > "$w/report" 2> "$w/error" || status=$?
 [ "$status" = "$expected" ] || { cat "$w/report" "$w/error";printf 'expected %s, got %s\n' "$expected" "$status" >&2;exit 1; }
 sh "$SELF/scripts/policy/format.sh" validate "$w/report"
}
run 0
grep -q 'result[[:space:]]clang22-every-host[[:space:]]pass' "$w/report"
sed 's|^CMAKE_AR:.*|CMAKE_AR:FILEPATH=/usr/bin/ar|' "$w/original" > "$w/CMakeCache.txt"
run 1
grep -q 'CMAKE_AR selects a tool outside' "$w/report"
cp "$w/original" "$w/CMakeCache.txt"
ln -sf /bin/sh "$prefix/bin/llvm-strip"
run 1
grep -q 'llvm-strip escapes the pinned compiler prefix' "$w/report"
rm "$prefix/bin/llvm-strip"
ln -s clang "$prefix/bin/llvm-strip"
run 0
printf '22.1.8-mavericks.36\n' > "$w/version"
run 1
grep -q 'installed manifest version differs from the pin' "$w/report"
printf '22.1.8-mavericks.37\n' > "$w/version"
sed '/^CMAKE_AR:/d' "$w/original" > "$w/CMakeCache.txt"
run 2
grep -q 'CMAKE_AR is missing or ambiguous' "$w/report"
printf 'PASS: policy-configured-clang-tools\n'
