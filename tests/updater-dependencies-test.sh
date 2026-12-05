#!/bin/sh
# platform: host-agnostic
# spec: MavericksSparkle.cmake -- the updater cannot load code from the product it replaces.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-dependencies.XXXXXX")
trap 'rm -rf "$w"' EXIT
tool="$here/scripts/policy/updater-dependencies.sh"
touch "$w/updater"
cat > "$w/reader" <<'READER'
#!/bin/sh
# spec: tests/updater-dependencies-test.sh -- require the same complete Mach-O load inspection as the updater build.
[ "$#" -eq 4 ] && [ "$1:$2:$3" = -arch:all:-L ] || exit 2
cat "$LOADED_NAMES"
READER
chmod 0755 "$w/reader"
OTOOL="$w/reader" LOADED_NAMES="$w/names"
export OTOOL LOADED_NAMES
cat > "$w/names" <<'LIBRARIES'
updater (architecture x86_64):
	@rpath/Sparkle.framework/Versions/A/Sparkle (compatibility version 1.0.0, current version 1.27.3)
	/System/Library/Frameworks/Cocoa.framework/Versions/A/Cocoa (compatibility version 1.0.0, current version 1.0.0)
updater (architecture arm64):
	@rpath/Sparkle.framework/Versions/A/Sparkle (compatibility version 1.0.0, current version 1.27.3)
	/usr/lib/libSystem.B.dylib (compatibility version 1.0.0, current version 1292.60.1)
LIBRARIES
sh "$tool" "$w/updater"
printf '\t/usr/local/mavergreen/widget/lib/widget.dylib (compatibility version 1.0.0, current version 1.0.0)\n' >> "$w/names"
rc=0
sh "$tool" "$w/updater" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 1 ] && grep -q 'widget.dylib' "$w/error" || exit 1
printf 'updater:\n' > "$w/names"
rc=0
sh "$tool" "$w/updater" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 4 ] || exit 1
printf 'PASS: updater-dependencies\n'
