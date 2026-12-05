#!/bin/sh
# platform: host-agnostic
#   usage: fetch-sdk-test.sh
#          fetch_sdk.sh selects the pin by arch, verifies it, and fails closed -- against file:// fixtures.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/fetch_sdk.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/fetch-sdk-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
leftovers() { find "$1" -mindepth 1 -name '.*'; }
fixture() {  # $1 = sdk dir name; prints "<tarball> <sha256>"
  mkdir -p "$w/src/$1/usr/lib"; : > "$w/src/$1/usr/lib/libSystem.tbd"
  printf 'SDK document\n' > "$w/src/$1/SDK release notes"
  ( cd "$w/src" && tar -czf "$w/$1.tar" "$1" ) || return 1
  printf '%s %s\n' "$w/$1.tar" "$(shasum -a 256 "$w/$1.tar" | awk '{print $1}')"
}
set -- $(fixture MacOSX11.3.sdk); t113="$1"; s113="$2"
set -- $(fixture MacOSX10.9.sdk); t109="$1"; s109="$2"

out="$(MAVERICKS_SDK_CACHE="$w/c1" MAVERICKS_SDK_URL="file://$t113" MAVERICKS_SDK_SHA256="$s113" sh "$S" --arch arm64)" \
  || { echo "FAIL: --arch arm64 with a verifying fixture must succeed"; exit 1; }
[ "$out" = "$w/c1/MacOSX11.3.sdk" ] || { echo "FAIL: --arch arm64 must print the 11.3 SDK dir, got: $out"; exit 1; }

out="$(MAVERICKS_SDK_CACHE="$w/c2" MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S")" \
  || { echo "FAIL: no --arch must default to x86_64 and succeed"; exit 1; }
[ "$out" = "$w/c2/MacOSX10.9.sdk" ] || { echo "FAIL: the default must be the 10.9 SDK dir, got: $out"; exit 1; }

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the pinned
#       10.9 SDK stays byte-for-byte the archive's (clang22's setup-sdk verifies the tree against it);
#       only a sibling made on request carries the SDKSettings.json Swift needs.
want_json='{"CanonicalName":"macosx10.9","MaximumDeploymentTarget":"10.9","Version":"10.9"}'
[ ! -e "$w/c2/MacOSX10.9.sdk/SDKSettings.json" ] || { echo "FAIL: the default fetch must leave no SDKSettings.json in the pinned 10.9 SDK"; exit 1; }
[ "$(cd "$w/c2" && find MacOSX10.9.sdk | LC_ALL=C sort)" = "$(cd "$w/src" && find MacOSX10.9.sdk | LC_ALL=C sort)" ] \
  || { echo "FAIL: the pinned 10.9 SDK's file list must equal the archive's"; exit 1; }
[ ! -e "$w/c1/MacOSX11.3.sdk/SDKSettings.json" ] || { echo "FAIL: the arm64 SDK ships its own SDKSettings.json; fetch_sdk.sh must not invent one"; exit 1; }
[ ! -e "$w/c2/with-sdk-settings-json" ] || { echo "FAIL: the default fetch must not make the sibling"; exit 1; }

mkdir -p "$w/c7/MacOSX10.9.sdk/usr/lib"
printf '%s\n' "$want_json" > "$w/c7/MacOSX10.9.sdk/SDKSettings.json"
out="$(MAVERICKS_SDK_CACHE="$w/c7" MAVERICKS_SDK_URL="file://$w/absent.tar" sh "$S")" \
  || { echo "FAIL: an already-unpacked 10.9 SDK must be used without a download"; exit 1; }
[ "$out" = "$w/c7/MacOSX10.9.sdk" ] || { echo "FAIL: an already-unpacked SDK must print its dir, got: $out"; exit 1; }
[ ! -e "$w/c7/MacOSX10.9.sdk/SDKSettings.json" ] || { echo "FAIL: the SDKSettings.json v1.0.544 wrote must be removed"; exit 1; }
[ ! -e "$w/c7/MacOSX10.9.sdk.tar.xz" ] || { echo "FAIL: healing the SDK must not download it"; exit 1; }
[ -z "$(leftovers "$w/c7")" ] || { echo "FAIL: healing the SDK left temp entries"; exit 1; }

printf '{"Version":"10.9"}\n' > "$w/c7/MacOSX10.9.sdk/SDKSettings.json"
MAVERICKS_SDK_CACHE="$w/c7" MAVERICKS_SDK_URL="file://$w/absent.tar" sh "$S" >/dev/null \
  || { echo "FAIL: a foreign SDKSettings.json must not fail the fetch"; exit 1; }
[ "$(cat "$w/c7/MacOSX10.9.sdk/SDKSettings.json")" = '{"Version":"10.9"}' ] || { echo "FAIL: a foreign SDKSettings.json must be left alone"; exit 1; }

# spec: scripts/fetch_sdk.sh -- matching bytes from a verified archive are Apple SDK data, not the legacy locally generated file.
mkdir "$w/vendor-sdk"
cp -R "$w/src/MacOSX10.9.sdk" "$w/vendor-sdk/"
printf '%s\n' "$want_json" > "$w/vendor-sdk/MacOSX10.9.sdk/SDKSettings.json"
(cd "$w/vendor-sdk" && tar -czf "$w/vendor-sdk.tar" MacOSX10.9.sdk) || exit 1
vendor_sha="$(shasum -a 256 "$w/vendor-sdk.tar" | awk '{print $1}')"
vendor_sdk() {
  MAVERICKS_SDK_CACHE="$w/vendor-cache" MAVERICKS_SDK_URL="file://$w/vendor-sdk.tar" \
   MAVERICKS_SDK_SHA256="$vendor_sha" sh "$S" --arch x86_64
}
vendor_root="$(vendor_sdk)"
cmp -s "$w/vendor-sdk/MacOSX10.9.sdk/SDKSettings.json" "$vendor_root/SDKSettings.json" \
 || { echo "FAIL: verified archive metadata was mistaken for locally generated settings"; exit 1; }
[ "$(MAVERICKS_SDK_SETTINGS_JSON=1 vendor_sdk)" = "$vendor_root" ]
cmp -s "$w/vendor-sdk/MacOSX10.9.sdk/SDKSettings.json" "$vendor_root/SDKSettings.json"
rm "$w/vendor-cache/MacOSX10.9.sdk.tar.xz"
[ "$(vendor_sdk)" = "$vendor_root" ]
cmp -s "$w/vendor-sdk/MacOSX10.9.sdk/SDKSettings.json" "$vendor_root/SDKSettings.json"

sib() { MAVERICKS_SDK_SETTINGS_JSON=1 MAVERICKS_SDK_CACHE="$w/c9" MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S" "$@"; }
out="$(sib)" || { echo "FAIL: MAVERICKS_SDK_SETTINGS_JSON=1 must succeed"; exit 1; }
[ "$out" = "$w/c9/with-sdk-settings-json/MacOSX10.9.sdk" ] || { echo "FAIL: the opt-in must print the sibling, got: $out"; exit 1; }
[ -f "$out/SDKSettings.json" ] && [ ! -L "$out/SDKSettings.json" ] || { echo "FAIL: the sibling's SDKSettings.json must be a real file"; exit 1; }
[ "$(cat "$out/SDKSettings.json")" = "$want_json" ] && [ "$(wc -l < "$out/SDKSettings.json" | tr -d ' ')" = 1 ] \
  || { echo "FAIL: the sibling's SDKSettings.json must be the pin's JSON plus a newline"; exit 1; }
[ -L "$out/usr" ] && [ "$(readlink "$out/usr")" = "$w/c9/MacOSX10.9.sdk/usr" ] \
  || { echo "FAIL: the sibling's entries must be symlinks to the pinned SDK's, absolute"; exit 1; }
[ -L "$out/SDK release notes" ] && [ "$(readlink "$out/SDK release notes")" = "$w/c9/MacOSX10.9.sdk/SDK release notes" ] \
  || { echo "FAIL: spaces in an SDK entry must survive the sibling overlay"; exit 1; }
[ -f "$out/usr/lib/libSystem.tbd" ] || { echo "FAIL: the sibling must resolve usr/lib through the symlink"; exit 1; }
[ ! -e "$w/c9/MacOSX10.9.sdk/SDKSettings.json" ] \
  && [ "$(cd "$w/c9" && find MacOSX10.9.sdk | LC_ALL=C sort)" = "$(cd "$w/src" && find MacOSX10.9.sdk | LC_ALL=C sort)" ] \
  || { echo "FAIL: the opt-in must leave the pinned SDK pristine"; exit 1; }
[ -z "$(leftovers "$w/c9")" ] || { echo "FAIL: the opt-in left temp entries: $(leftovers "$w/c9")"; exit 1; }
ino="$(ls -i "$out/SDKSettings.json" | awk '{print $1}')"
sib >/dev/null || { echo "FAIL: a repeated opt-in must succeed"; exit 1; }
[ "$(ls -i "$out/SDKSettings.json" | awk '{print $1}')" = "$ino" ] || { echo "FAIL: a correct sibling must not be rebuilt"; exit 1; }

printf '{"Version":' > "$out/SDKSettings.json"

# spec: scripts/fetch_sdk.sh -- a concurrent overlay publisher owns the replacement while the lock is held.
overlay_lock=$w/c9/with-sdk-settings-json/.mav-overlay.lock
: > "$overlay_lock"
if (SHIPYARD_FETCH_LOCK_TRIES=1 sib) > "$w/locked-overlay-out" 2> "$w/locked-overlay-error";then
  echo "FAIL: sibling repair ran while another publisher held the lock"
  exit 1
fi
grep -q 'SDK overlay lock is held' "$w/locked-overlay-error"
[ "$(cat "$out/SDKSettings.json")" = '{"Version":' ]
rm "$overlay_lock"

mkdir "$w/fail-overlay-move"
FIXTURE_OVERLAY_DEST=$out; export FIXTURE_OVERLAY_DEST
cat > "$w/fail-overlay-move/mv" <<'MOVE'
#!/bin/sh
case "$1" in */.new.*/new) [ "$2" != "$FIXTURE_OVERLAY_DEST" ] || exit 1 ;; esac
exec /bin/mv "$@"
MOVE
chmod 755 "$w/fail-overlay-move/mv"
if (PATH="$w/fail-overlay-move:$PATH" sib) > "$w/overlay-move-out" 2> "$w/overlay-move-error";then
  echo "FAIL: sibling succeeds after its staged directory could not be published"
  exit 1
fi
grep -q 'cannot publish the SDK overlay' "$w/overlay-move-error"
[ "$(cat "$out/SDKSettings.json")" = '{"Version":' ]
[ -z "$(leftovers "$w/c9")" ]
sib >/dev/null || { echo "FAIL: the opt-in must repair a sibling with wrong JSON"; exit 1; }
[ "$(cat "$out/SDKSettings.json")" = "$want_json" ] || { echo "FAIL: the opt-in must replace a sibling's wrong JSON"; exit 1; }
rm "$out/usr"
sib >/dev/null || { echo "FAIL: the opt-in must repair a sibling missing an entry"; exit 1; }
[ -f "$out/usr/lib/libSystem.tbd" ] || { echo "FAIL: the opt-in must restore a missing sibling entry"; exit 1; }
ln -sfn /nonexistent "$out/usr"
sib >/dev/null || { echo "FAIL: the opt-in must repair a sibling with a stale entry"; exit 1; }
[ -f "$out/usr/lib/libSystem.tbd" ] || { echo "FAIL: the opt-in must restore a stale sibling entry"; exit 1; }

relative_overlay="$(cd "$w" && MAVERICKS_SDK_SETTINGS_JSON=1 MAVERICKS_SDK_CACHE=relative-cache \
  MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S")"
[ -f "$w/$relative_overlay/usr/lib/libSystem.tbd" ] || { echo "FAIL: the relative cache overlay has dangling entries"; exit 1; }

out="$(MAVERICKS_SDK_SETTINGS_JSON=1 MAVERICKS_SDK_CACHE="$w/c10" MAVERICKS_SDK_URL="file://$t113" MAVERICKS_SDK_SHA256="$s113" sh "$S" --arch arm64)" \
  || { echo "FAIL: the opt-in on arm64 must succeed"; exit 1; }
[ "$out" = "$w/c10/MacOSX11.3.sdk" ] || { echo "FAIL: the opt-in on arm64 must print the pristine 11.3 SDK, got: $out"; exit 1; }
[ ! -e "$w/c10/with-sdk-settings-json" ] || { echo "FAIL: the opt-in on arm64 must make no sibling"; exit 1; }

for v in 0 yes true; do
  rc=0; MAVERICKS_SDK_SETTINGS_JSON=$v MAVERICKS_SDK_CACHE="$w/c11" sh "$S" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: MAVERICKS_SDK_SETTINGS_JSON=$v is a usage error (2), got $rc"; exit 1; }
done
MAVERICKS_SDK_SETTINGS_JSON= MAVERICKS_SDK_CACHE="$w/c2" MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S" >/dev/null \
  || { echo "FAIL: an empty MAVERICKS_SDK_SETTINGS_JSON is the same as unset"; exit 1; }

mkdir -p "$w/c8/MacOSX11.3.sdk/usr/lib"
printf '{"Version":"11.3"}' > "$w/c8/MacOSX11.3.sdk/SDKSettings.json"
MAVERICKS_SDK_CACHE="$w/c8" sh "$S" --arch arm64 >/dev/null || { echo "FAIL: a cached arm64 SDK must be used"; exit 1; }
[ "$(cat "$w/c8/MacOSX11.3.sdk/SDKSettings.json")" = '{"Version":"11.3"}' ] \
  || { echo "FAIL: the arm64 SDK's own SDKSettings.json must be left as shipped"; exit 1; }

if MAVERICKS_SDK_CACHE="$w/c3" MAVERICKS_SDK_URL="file://$t113" MAVERICKS_SDK_SHA256="$s109" sh "$S" --arch arm64 >/dev/null 2>&1; then
  echo "FAIL: a checksum mismatch must fail"; exit 1
fi
[ ! -e "$w/c3/MacOSX11.3.sdk" ] || { echo "FAIL: a checksum mismatch must leave no SDK dir behind"; exit 1; }
[ ! -e "$w/c3/MacOSX11.3.sdk.tar.xz" ] \
  || { echo "FAIL: a checksum mismatch must not keep the bad tarball, or every later run fails on it"; exit 1; }

set -- $(fixture MacOSX26.1.sdk); t261="$1"; s261="$2"
out="$(MAVERICKS_SDK_CACHE="$w/c11" MAVERICKS_SDK_URL="file://$t261" MAVERICKS_SDK_SHA256="$s261" sh "$S" --version 26.1)" \
  || { echo "FAIL: --version 26.1 with a verifying fixture must succeed"; exit 1; }
[ "$out" = "$w/c11/MacOSX26.1.sdk" ] || { echo "FAIL: --version 26.1 must print the 26.1 SDK dir, got: $out"; exit 1; }
out="$(MAVERICKS_SDK_CACHE="$w/c12" MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S" --version 10.9)" \
  || { echo "FAIL: --version 10.9 must succeed"; exit 1; }
[ "$out" = "$w/c12/MacOSX10.9.sdk" ] || { echo "FAIL: --version 10.9 must print the 10.9 SDK dir, got: $out"; exit 1; }
rc=0; sh "$S" --version 10.0 >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL: an unpinned version is a usage error (2), got $rc"; exit 1; }
rc=0; MAVERICKS_SDK_SETTINGS_JSON=1 sh "$S" --version 10.9 >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL: MAVERICKS_SDK_SETTINGS_JSON=1 with --version is a usage error (2), got $rc"; exit 1; }
rc=0; sh "$S" --version >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL: --version with no value is a usage error (2), got $rc"; exit 1; }
rc=0; sh "$S" --arch i386 >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL: an arch with no pin is a usage error (2), got $rc"; exit 1; }
rc=0; sh "$S" --arch >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL: --arch with no value is a usage error (2), got $rc"; exit 1; }

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- a consumer
#       that copies fetch_sdk.sh and mavericks_fetch.sh into its own libexec/ but not sdk-pins.sh gets a
#       usage error naming the missing file, not the shell's own "sdk-pins.sh: not found".
mkdir -p "$w/lonely"
cp "$S" "$here/../scripts/mavericks_fetch.sh" "$w/lonely/"
rc=0; err="$(sh "$w/lonely/fetch_sdk.sh" 2>&1 >/dev/null)" || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL: fetch_sdk.sh without sdk-pins.sh beside it must exit 2, got $rc: $err"; exit 1; }
printf '%s' "$err" | grep -q 'sdk-pins\.sh is missing' \
  || { echo "FAIL: fetch_sdk.sh without sdk-pins.sh must say sdk-pins.sh is missing, got: $err"; exit 1; }

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the SDK keeps
#       its MH_DYLIB_STUB form on every host. No host asks xcrun or runs tapi,
#       even where both exist. Fake sw_vers, xcrun, otool and tapi on PATH, logging, so this runs anywhere.
mkdir -p "$w/bin"
printf '#!/bin/sh\necho "$FAKE_OS"\n' > "$w/bin/sw_vers"
printf '#!/bin/sh\necho "xcrun $*" >> "%s/tools.log"\necho "%s/bin/tapi"\n' "$w" "$w" > "$w/bin/xcrun"
printf '#!/bin/sh\necho "otool $*" >> "%s/tools.log"\nprintf "a\\nb\\nc\\n0 0 0 0 9\\n"\n' "$w" > "$w/bin/otool"
printf '#!/bin/sh\necho "tapi $*" >> "%s/tools.log"\n' "$w" > "$w/bin/tapi"
chmod +x "$w/bin/sw_vers" "$w/bin/xcrun" "$w/bin/otool" "$w/bin/tapi"
mkdir -p "$w/stub/MacOSX10.9.sdk/usr/lib/system" "$w/stub/MacOSX10.9.sdk/System/Library/Frameworks/Foo.framework"
printf 'stub' > "$w/stub/MacOSX10.9.sdk/usr/lib/libSystem.B.dylib"
ln -s libSystem.B.dylib "$w/stub/MacOSX10.9.sdk/usr/lib/libSystem.dylib"
printf 'stub' > "$w/stub/MacOSX10.9.sdk/usr/lib/system/libsystem_c.dylib"
printf 'stub' > "$w/stub/MacOSX10.9.sdk/System/Library/Frameworks/Foo.framework/Foo"
( cd "$w/stub" && tar -czf "$w/stub.tar" MacOSX10.9.sdk ) || exit 1
sstub="$(shasum -a 256 "$w/stub.tar" | awk '{print $1}')"
for os in 10.9.5 13.0; do
  : > "$w/tools.log"
  FAKE_OS=$os PATH="$w/bin:$PATH" MAVERGREEN_PROGRESS=1 MAVERICKS_SDK_CACHE="$w/c-$os" MAVERICKS_SDK_URL="file://$w/stub.tar" MAVERICKS_SDK_SHA256="$sstub" \
    sh "$S" > /dev/null 2> "$w/err-$os" || { echo "FAIL: a first fetch on $os must succeed"; exit 1; }
  [ ! -s "$w/tools.log" ] || { echo "FAIL: a first fetch on $os must run no tapi, xcrun or otool, ran: $(cat "$w/tools.log")"; exit 1; }
  d="$( (cd "$w/stub" && find MacOSX10.9.sdk) | LC_ALL=C sort)"
  [ "$(cd "$w/c-$os" && find MacOSX10.9.sdk | LC_ALL=C sort)" = "$d" ] \
    || { echo "FAIL: a first fetch on $os must keep the SDK's files as shipped, got: $(cd "$w/c-$os" && find MacOSX10.9.sdk -name '*.tbd')"; exit 1; }
  [ "$(cat "$w/c-$os/MacOSX10.9.sdk/usr/lib/libSystem.B.dylib")" = stub ] && [ -L "$w/c-$os/MacOSX10.9.sdk/usr/lib/libSystem.dylib" ] \
    || { echo "FAIL: a first fetch on $os must keep libSystem's stub and its link unchanged"; exit 1; }
  ! grep -qi 'tbd\|stub' "$w/err-$os" || { echo "FAIL: progress on $os must say nothing about converting, got: $(cat "$w/err-$os")"; exit 1; }
done

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- an archive
#       that flattened Apple's framework links into copies gets them back, only over byte-identical copies.
tree_of() { ( cd "$1" && find . | LC_ALL=C sort | while IFS= read -r p; do
  if [ -L "$p" ]; then echo "$p -> $(readlink "$p")"; else echo "$p $(ls -ld "$p" | cut -c1-10)"; fi; done ); }
fw() {  # $1 sdk root, $2 framework path, $3 its name: Versions/A, flattened into Current and the top level
  mkdir -p "$1/$2/Versions/A/Headers"
  printf '%s\n' "$3 stub" > "$1/$2/Versions/A/$3.tbd"; printf '%s\n' "int $3;" > "$1/$2/Versions/A/Headers/$3.h"
  chmod 644 "$1/$2/Versions/A/$3.tbd" "$1/$2/Versions/A/Headers/$3.h"
}
flatten() {  # $1 framework dir: copy Versions/A to Current and its entries to the top level
  cp -Rp "$1/Versions/A" "$1/Versions/Current"
  for e in "$1/Versions/A"/*; do cp -Rp "$e" "$1/${e##*/}"; done
}
r="$w/flat/MacOSX26.1.sdk"; F="$r/System/Library/Frameworks"
mkdir -p "$r/usr/lib"; : > "$r/usr/lib/libSystem.tbd"
fw "$r" System/Library/Frameworks/Foo.framework Foo
fw "$r" System/Library/Frameworks/Foo.framework/Versions/A/Frameworks/Bar.framework Bar
flatten "$F/Foo.framework/Versions/A/Frameworks/Bar.framework"
flatten "$F/Foo.framework"
fw "$r" System/Library/Frameworks/Diff.framework Diff
flatten "$F/Diff.framework"
printf 'other\n' > "$F/Diff.framework/Versions/Current/Diff.tbd"
fw "$r" System/Library/Frameworks/Mode.framework Mode
flatten "$F/Mode.framework"
chmod 755 "$F/Mode.framework/Versions/Current/Mode.tbd" "$F/Mode.framework/Mode.tbd"
( cd "$w/flat" && tar -czf "$w/flat.tar" MacOSX26.1.sdk ) || exit 1
sflat="$(shasum -a 256 "$w/flat.tar" | awk '{print $1}')"
out="$(MAVERICKS_SDK_CACHE="$w/c13" MAVERICKS_SDK_URL="file://$w/flat.tar" MAVERICKS_SDK_SHA256="$sflat" sh "$S" --version 26.1)" \
  || { echo "FAIL: a flattened SDK must fetch"; exit 1; }
G="$out/System/Library/Frameworks"
link() { [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ] || { echo "FAIL: $1 must link to $2, got: $(ls -ld "$1")"; exit 1; }; }
link "$G/Foo.framework/Versions/Current" A
link "$G/Foo.framework/Foo.tbd" Versions/Current/Foo.tbd
link "$G/Foo.framework/Headers" Versions/Current/Headers
link "$G/Foo.framework/Frameworks" Versions/Current/Frameworks
link "$G/Foo.framework/Versions/A/Frameworks/Bar.framework/Versions/Current" A
link "$G/Foo.framework/Versions/A/Frameworks/Bar.framework/Bar.tbd" Versions/Current/Bar.tbd
[ "$(cat "$G/Foo.framework/Headers/Foo.h")" = 'int Foo;' ] || { echo "FAIL: a restored link must reach the same header"; exit 1; }
[ -d "$G/Diff.framework/Versions/Current" ] && [ ! -L "$G/Diff.framework/Versions/Current" ] \
  || { echo "FAIL: a Versions/Current that differs from every sibling must stay a directory"; exit 1; }
[ "$(cat "$G/Diff.framework/Versions/Current/Diff.tbd")" = other ] || { echo "FAIL: a differing Current must keep its own bytes"; exit 1; }
[ ! -L "$G/Diff.framework/Diff.tbd" ] || { echo "FAIL: a top-level copy that differs from Current's must stay a file"; exit 1; }
[ -d "$G/Mode.framework/Versions/Current" ] && [ ! -L "$G/Mode.framework/Versions/Current" ] \
  || { echo "FAIL: a mode difference must keep Versions/Current a directory"; exit 1; }
link "$G/Mode.framework/Mode.tbd" Versions/Current/Mode.tbd
[ ! -L "$G/Mode.framework/Versions/Current/Mode.tbd" ] || { echo "FAIL: nothing inside a kept Current is linked"; exit 1; }
[ -z "$(leftovers "$w/c13")" ] || { echo "FAIL: restoring links left temp entries: $(leftovers "$w/c13")"; exit 1; }
( cd "$w/c13" && tar -czf "$w/linked.tar" MacOSX26.1.sdk ) || exit 1
slinked="$(shasum -a 256 "$w/linked.tar" | awk '{print $1}')"
out2="$(MAVERICKS_SDK_CACHE="$w/c14" MAVERICKS_SDK_URL="file://$w/linked.tar" MAVERICKS_SDK_SHA256="$slinked" sh "$S" --version 26.1)" \
  || { echo "FAIL: an already-linked SDK must fetch"; exit 1; }
[ "$(tree_of "$out2")" = "$(tree_of "$out")" ] || { echo "FAIL: an already-linked SDK must come out unchanged"; exit 1; }
chmod 755 "$F/Mode.framework/Versions/A/Mode.tbd"
( cd "$w/flat" && tar -cjf "$w/flat.tar.bz2" MacOSX26.1.sdk ) || exit 1
sbz="$(shasum -a 256 "$w/flat.tar.bz2" | awk '{print $1}')"
out3="$(MAVERICKS_SDK_CACHE="$w/c15" MAVERICKS_SDK_URL="file://$w/flat.tar.bz2" MAVERICKS_SDK_SHA256="$sbz" sh "$S" --version 26.1)" \
  || { echo "FAIL: a .tar.bz2 SDK must fetch"; exit 1; }
link "$out3/System/Library/Frameworks/Mode.framework/Versions/Current" A

# spec: scripts/fetch_sdk.sh -- framework enumeration must complete before publishing a shared SDK.
mkdir "$w/broken-find"
cat > "$w/broken-find/find" <<'SH'
#!/bin/sh
case "$1" in */.mav-extract.*) exit 2 ;; esac
exec "$REAL_FIND" "$@"
SH
chmod +x "$w/broken-find/find"
rc=0
REAL_FIND="$(command -v find)" PATH="$w/broken-find:$PATH" MAVERICKS_SDK_CACHE="$w/failed-walk" \
  MAVERICKS_SDK_URL="file://$w/flat.tar" MAVERICKS_SDK_SHA256="$sflat" sh "$S" --version 26.1 \
  > "$w/failed-walk-out" 2> "$w/failed-walk-error" || rc=$?
[ "$rc" -eq 1 ] || { echo "FAIL: incomplete framework enumeration must fail, got $rc"; exit 1; }
[ ! -s "$w/failed-walk-out" ] && [ ! -e "$w/failed-walk/MacOSX26.1.sdk" ] \
  || { echo "FAIL: incomplete framework enumeration exposed an SDK"; exit 1; }
grep -q 'cannot restore the framework links' "$w/failed-walk-error"

# platform: concurrent fetches into one cache (six test files share it once they run in parallel) must
#           each print the SDK, with no half-written tarball or half-moved tree left behind.
MAVERICKS_SDK_CACHE="$w/c6" MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S" > "$w/o1" & p1=$!
MAVERICKS_SDK_CACHE="$w/c6" MAVERICKS_SDK_URL="file://$t109" MAVERICKS_SDK_SHA256="$s109" sh "$S" > "$w/o2" & p2=$!
r1=0; r2=0; wait "$p1" || r1=$?; wait "$p2" || r2=$?
[ "$r1" -eq 0 ] && [ "$r2" -eq 0 ] || { echo "FAIL: concurrent cold fetches must both exit 0, got $r1 and $r2"; exit 1; }
[ "$(cat "$w/o1")" = "$w/c6/MacOSX10.9.sdk" ] && [ "$(cat "$w/o2")" = "$w/c6/MacOSX10.9.sdk" ] \
  || { echo "FAIL: concurrent cold fetches must both print the SDK dir, got: $(cat "$w/o1") and $(cat "$w/o2")"; exit 1; }
[ -f "$w/c6/MacOSX10.9.sdk/usr/lib/libSystem.tbd" ] || { echo "FAIL: concurrent cold fetch lost the SDK contents"; exit 1; }
[ -z "$(leftovers "$w/c6")" ] || { echo "FAIL: concurrent cold fetch left temp entries: $(leftovers "$w/c6")"; exit 1; }

echo "PASS: fetch-sdk"
