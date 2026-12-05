#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/product-display-identity.sh -- a display-name edit cannot change an installed functional identity.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/product-display-identity-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
prefix=$w/stage/usr/local/mavergreen/cmake
mkdir -p "$prefix/bin" "$w/stage/Applications/Old Display.app/Contents/MacOS"
printf '#!/bin/sh\nexit 0\n' > "$prefix/bin/cmake"
printf '#!/bin/sh\nexit 0\n' > "$w/stage/Applications/Old Display.app/Contents/MacOS/worker"
chmod 755 "$prefix/bin/cmake" "$w/stage/Applications/Old Display.app/Contents/MacOS/worker"
cat > "$w/stage/Applications/Old Display.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.mavergreen.cmake</string>
<key>CFBundleExecutable</key><string>worker</string>
</dict></plist>
PLIST

package() {
 display=$1;output=$2
 sh "$here/scripts/render-manifest.sh" --stage "$w/stage" --product cmake --name "$display" --version 1.0 > "$w/manifest.log"
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/stage" --identifier dev.mavergreen.cmake \
  --install-location / --version 1.0 --out "$w/$output.pkg" > "$w/build"
}
mkdir -p "$prefix/share/cmake-4.4"
printf 'earlier release resource\n' > "$prefix/share/cmake-4.4/version.txt"
package 'Old Display' old
rm -r "$prefix/share/cmake-4.4"
mkdir -p "$prefix/share/cmake-4.5"
printf 'release-local resource\n' > "$prefix/share/cmake-4.5/version.txt"
cp "$prefix/bin/cmake" "$prefix/bin/new-command"
package 'Old Display' stable
rm "$prefix/bin/new-command"
mv "$w/stage/Applications/Old Display.app" "$w/stage/Applications/New Display.app"
package 'New Display' new
check=$here/scripts/policy/product-display-identity.sh
sh "$check" cmake "$w/old.pkg" "$w/new.pkg" > "$w/out"
sh "$here/scripts/policy/format.sh" validate "$w/out"

# spec: scripts/policy/product-display-identity.sh -- preserve literal predecessor paths separately from display-only comparison.
layout() {
  rc=0
  sh "$check" --layout-retirement cmake "$w/old.pkg" "$w/$1.pkg" > "$w/out" 2> "$w/err" || rc=$?
  [ "$rc" = "$2" ] && sh "$here/scripts/policy/format.sh" validate "$w/out" ||
    { cat "$w/out" "$w/err" >&2;exit 1; }
  awk -F '\t' -v verdict="$3" '$1=="result" && $2=="layout-retirement" && $3==verdict{ok=1} END{exit !ok}' "$w/out"
}
layout stable 0 pass
layout new 1 fail
grep -Fq 'Applications/Old Display.app/Contents/MacOS/worker' "$w/out"
for changed in command internal;do
 case "$changed" in
  command) mv "$prefix/bin/cmake" "$prefix/bin/new-display";;
  internal) mv "$prefix/bin/new-display" "$prefix/bin/cmake"
   mv "$w/stage/Applications/New Display.app/Contents/MacOS/worker" "$w/stage/Applications/New Display.app/Contents/MacOS/new-worker";;
 esac
 package 'New Display' "$changed"
 rc=0
 sh "$check" cmake "$w/old.pkg" "$w/$changed.pkg" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = 1 ] && [ ! -s "$w/out" ] && grep -qF 'functional installed paths changed' "$w/err" ||
  { cat "$w/err";printf 'FAIL: expected %s rename to fail, got %s\n' "$changed" "$rc";exit 1; }
done
layout command 1 fail
grep -Fq 'usr/local/mavergreen/cmake/bin/cmake' "$w/out"
printf 'PASS: policy-product-display-identity\n'
