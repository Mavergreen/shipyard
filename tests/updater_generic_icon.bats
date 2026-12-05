#!/usr/bin/env bats
# platform: host-agnostic
SHARED="${BATS_TEST_DIRNAME}/.."
. "$SHARED/tests/lib/objc-cmake-args.sh"

mk() {
  d="$(mktemp -d "${TMPDIR:-/tmp}/updgen.XXXXXX")"
  mkdir -p "$d/src/Fake.framework"
  printf 'solid-fill placeholder\n' > "$d/src/placeholder.icns"
  shasum -a 256 "$d/src/placeholder.icns" > "$d/deny.sha256"
  cat > "$d/src/CMakeLists.txt" <<EOF
cmake_minimum_required(VERSION 3.16)
project(t LANGUAGES OBJC)
include("${SHARED}/MavericksSparkle.cmake")
set(MAVERICKS_PLACEHOLDER_DENYLIST "$d/deny.sha256")
mavericks_add_updater_app(
  PRODUCT $1
  CONFIRM_TITLE T CONFIRM_BODY B
  VERSION 1.0.0 ED_PUBKEY AAAA SPARKLE_FRAMEWORK "$d/src/Fake.framework"
  $2)
${3:-}
EOF
  objc_cmake_args "$SHARED"
  [ -z "${MK_REGISTRY:-}" ] || export MAVERGREEN_PRODUCT_NAMES="$MK_REGISTRY"
  run objc_cmake -S "$d/src" -B "$d/b"
}

@test "add_updater_app: no ICON and no opt-in -> configure FATAL" {
  mk openssh ""
  [ "$status" -ne 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
  [[ "$output" == *"no ICON"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}

@test "add_updater_app: declared missing icon or directory fails during configure" {
  for specified in missing.icns Fake.framework; do
    mk openssh "ICON \"\${CMAKE_CURRENT_SOURCE_DIR}/$specified\" ALLOW_GENERIC"
    [ "$status" -ne 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
    [[ "$output" == *"Refusing to build openssh-updater"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
    rm -rf "$d"
  done
}

@test "add_updater_app: registered placeholder requires explicit ALLOW_GENERIC" {
  icon='ICON "${CMAKE_CURRENT_SOURCE_DIR}/placeholder.icns"'
  mk openssh "$icon"
  [ "$status" -ne 0 ] && [[ "$output" == *"PLACEHOLDER"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
  rm -rf "$d"
  mk openssh "$icon ALLOW_GENERIC"
  [ "$status" -eq 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
  grep -A1 CFBundleIconFile "$d/b/openssh-updater-Info.plist" | grep -q '<string>placeholder</string>' \
    || { cat "$d/b/openssh-updater-Info.plist"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}

@test "add_updater_app: ALLOW_GENERIC -> configures with an empty CFBundleIconFile" {
  mk openssh "ALLOW_GENERIC"
  st=$status; out="$output"
  [ "$st" -eq 0 ] || { echo "$out"; rm -rf "$d"; return 1; }
  [[ "$out" == *"GENERIC macOS app icon"* ]] || { echo "$out"; rm -rf "$d"; return 1; }
  grep -A1 'CFBundleIconFile' "$d/b/openssh-updater-Info.plist" | grep -q '<string></string>' \
    || { echo "CFBundleIconFile not empty:"; cat "$d/b/openssh-updater-Info.plist"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}

@test "add_updater_app: the name, bundle id and feed come from the registry" {
  mk openssh "ALLOW_GENERIC"
  [ "$status" -eq 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
  p="$d/b/openssh-updater-Info.plist"
  grep -A1 CFBundleExecutable "$p" | grep -q '<string>openssh-updater</string>' \
    || { cat "$p"; rm -rf "$d"; return 1; }
  grep -A1 CFBundleIdentifier "$p" | grep -q '<string>dev.mavergreen.openssh.updater</string>' \
    || { cat "$p"; rm -rf "$d"; return 1; }
  grep -A1 SUFeedURL "$p" | grep -q '<string>https://github.com/Mavergreen/openssh/releases/latest/download/openssh.xml</string>' \
    || { cat "$p"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}

@test "add_updater_app: the target and bundle id are published to the caller, for product code that names the updater" {
  mk go126 "ALLOW_GENERIC" 'message(STATUS "updater=[${MAVERICKS_UPDATER_TARGET}] id=[${MAVERICKS_UPDATER_BUNDLE_ID}]")'
  [ "$status" -eq 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
  [[ "$output" == *"updater=[go126-updater] id=[dev.mavergreen.golang.go126.updater]"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}

@test "add_updater_app: NAME, BUNDLE_ID and FEED_URL are refused -- the registry owns them" {
  for a in "NAME U" "BUNDLE_ID com.example.U" "FEED_URL http://x/appcast.xml"; do
    mk openssh "ALLOW_GENERIC $a"
    [ "$status" -ne 0 ] || { echo "$a was accepted: $output"; rm -rf "$d"; return 1; }
    [[ "$output" == *"derived from shipyard's scripts/product-names"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
    rm -rf "$d"
  done
}

@test "add_updater_app: an unregistered PRODUCT is refused" {
  mk no-such-product "ALLOW_GENERIC"
  [ "$status" -ne 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
  [[ "$output" == *"not in shipyard's scripts/product-names"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}

@test "add_updater_app: an unreadable registry is refused, naming the product" {
  MK_REGISTRY="${TMPDIR:-/tmp}/no-such-registry.$$" mk openssh "ALLOW_GENERIC"
  [ "$status" -ne 0 ] || { echo "$output"; rm -rf "$d"; return 1; }
  [[ "$output" == *"PRODUCT 'openssh'"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
  [[ "$output" == *"cannot read the registry"* ]] || { echo "$output"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
