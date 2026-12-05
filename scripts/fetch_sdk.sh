#!/bin/sh
# platform: host-agnostic
#   usage: fetch_sdk.sh [--arch x86_64|arm64 | --version VERSION]
#          Fetches + caches + checksum-verifies the family's PINNED SDK for one arch (sdk-pins.sh):
#          MacOSX10.9.sdk for x86_64 (the default), MacOSX11.3.sdk for arm64. --version fetches any
#          version shipyard_sdk_versions lists, build target or not (26.1 is fetch-only). Prints the SDK root on
#          stdout, exactly as its archive shipped it, except that inside each *.framework a copy byte-identical
#          (mode included) to its Apple link target becomes that relative link again: Versions/Current to the
#          one Versions/<X> it equals, and a top-level entry to Versions/Current/<entry>. A native 10.9
#          build uses this pin too, never xcrun's own SDK (MavericksToolchain.cmake).
#          MAVERICKS_SDK_SETTINGS_JSON=1 prints instead, for an arch whose pin has none (x86_64), a sibling
#          <cache>/with-sdk-settings-json/<SDK dir>: symlinks to the pinned SDK's entries plus the
#          SDKSettings.json Swift reads its SDK version from. The sibling is interim until clang22's
#          setup-sdk accepts that file in the pinned SDK.
#          Apple SDK bytes are never committed -- this is a build-time fetch. The cache default is per-machine and durable:
#          TMPDIR gets purged by macOS (stranding the path CMake cached at configure time).
#          MAVERICKS_SDK_URL / MAVERICKS_SDK_SHA256 override the selected arch's pin (the tests use
#          them); MAVERICKS_SDK_CACHE moves the cache. Exit 2 on a usage error, a bad
#          MAVERICKS_SDK_SETTINGS_JSON, or an arch with no pin.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- a repo that
#       ships this script (a toolchain's libexec/, e.g.) ships its two sourced helpers beside it.
[ -f "$SELF/sdk-pins.sh" ] || { echo "fetch_sdk: sdk-pins.sh is missing beside $0 -- copy it with fetch_sdk.sh and mavericks_fetch.sh (SKILL.md \"SDK pinning\")" >&2; exit 2; }
. "$SELF/mavericks_fetch.sh"
. "$SELF/sdk-pins.sh"
ARCH=x86_64; VERSION=
case "$#:${1:-}" in
  0:) ;;
  2:--arch) ARCH="$2" ;;
  2:--version) VERSION="$2"; ARCH= ;;
  *) echo "usage: fetch_sdk.sh [--arch x86_64|arm64 | --version VERSION]" >&2; exit 2 ;;
esac
case "${MAVERICKS_SDK_SETTINGS_JSON:-}" in
  ""|1) ;;
  *) echo "fetch_sdk: MAVERICKS_SDK_SETTINGS_JSON must be unset, empty or 1" >&2; exit 2 ;;
esac
if [ -n "$VERSION" ]; then
  [ "${MAVERICKS_SDK_SETTINGS_JSON:-}" != 1 ] || { echo "fetch_sdk: MAVERICKS_SDK_SETTINGS_JSON=1 takes --arch, not --version" >&2; exit 2; }
  pin="$(shipyard_sdk_pin_version "$VERSION")" || { echo "fetch_sdk: no pinned SDK version '$VERSION' (pinned: $(shipyard_sdk_versions | tr '\n' ' '))" >&2; exit 2; }
else
  pin="$(shipyard_sdk_pin "$ARCH")" || { echo "fetch_sdk: no pinned SDK for arch '$ARCH' (x86_64 and arm64 have one)" >&2; exit 2; }
fi
# shellcheck disable=SC2086  # the pin is four space-free words by construction
set -- $pin
CACHE="${MAVERICKS_SDK_CACHE:-$HOME/Library/Caches/mavericks-sdk}"
URL="${MAVERICKS_SDK_URL:-$1}"
SHA="${MAVERICKS_SDK_SHA256:-$2}"
SDK="$CACHE/$4"
_fl_mode() {
  listing="$(LC_ALL=C ls -ld "$1")" || return 2
  printf '%.10s\n' "$listing"
}
_fl_list() {
  listing="$(cd "$1" && _fl_mode . && LC_ALL=C ls -lRA .)" || return 2
  printf '%s\n' "$listing" | awk '/^\./ { print; next } /^total / || NF == 0 { next }
    { m = substr($1, 1, 10); sub(/^[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ /, ""); print m, $0 }'
}
_fl_same() {
  if [ -d "$1" ] && [ -d "$2" ]; then
    left="$(_fl_list "$1")" && right="$(_fl_list "$2")" || return 2
    [ "$left" = "$right" ] || return 1
    diff -r "$1" "$2" >/dev/null 2>&1
  elif [ -f "$1" ] && [ -f "$2" ]; then
    left="$(_fl_mode "$1")" && right="$(_fl_mode "$2")" || return 2
    [ "$left" = "$right" ] || return 1
    cmp -s "$1" "$2"
  else
    return 1
  fi
}
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- Apple's
#       framework links replace copies only where the copy is byte-identical, mode included, to its target.
restore_framework_links() (
  listing="$(find "$1" -type d -name '*.framework' -print)" || return 1
  [ -n "$listing" ] || return 0
  ordered="$(printf '%s\n' "$listing" | LC_ALL=C sort -r)" || return 1
  while IFS= read -r fw; do
    v="$fw/Versions"
    if [ -d "$v/Current" ] && [ ! -L "$v/Current" ] && [ ! -L "$v" ]; then
      match=; n=0
      for x in "$v"/*; do
        [ "${x##*/}" != Current ] && [ -d "$x" ] && [ ! -L "$x" ] || continue
        if _fl_same "$v/Current" "$x"; then
          match="${x##*/}"; n=$((n + 1))
        else
          [ "$?" -eq 1 ] || return 1
        fi
      done
      if [ "$n" -eq 1 ]; then rm -rf "$v/Current" && ln -s "$match" "$v/Current" || exit 1; fi
    fi
    [ -d "$v/Current" ] || continue
    for e in "$fw"/* "$fw"/.[!.]* "$fw"/..?*; do
      [ -e "$e" ] && [ ! -L "$e" ] && [ "${e##*/}" != Versions ] || continue
      if _fl_same "$e" "$v/Current/${e##*/}"; then
        :
      else
        [ "$?" -eq 1 ] || return 1
        continue
      fi
      rm -rf "$e" && ln -s "Versions/Current/${e##*/}" "$e" || exit 1
    done
  done <<EOF
$ordered
EOF
)
if [ ! -d "$SDK" ]; then
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the SDK is
  #       published as shipped, stubs and all, on every host: never converted to .tbd.
  x="$(shipyard_fetch_extract "$URL" "$SHA" "$CACHE" "$3")"
  restore_framework_links "$x" || { rm -rf "$x"; echo "fetch_sdk: cannot restore the framework links in $x" >&2; exit 1; }
  shipyard_fetch_publish "$CACHE" "$x"
fi
[ -d "$SDK/usr/lib" ] || { echo "SDK missing usr/lib: $SDK" >&2; exit 1; }
# spec: tests/fetch-sdk-test.sh -- remove the exact legacy generated JSON only when the verified archive did not supply it.
archive_has_sdk_settings() (
  # spec: tests/fetch-sdk-test.sh -- the official Mavericks pin is known to have no JSON even if its archive was discarded.
  if [ ! -f "$1" ];then
    [ "$SHA" != "$3" ]
    exit "$?"
  fi
  cached_hash="$(shasum -a 256 < "$1")" || exit 2
  [ "${cached_hash%% *}" = "$SHA" ] || exit 2
  members="$(tar -tf "$1")" || exit 2
  printf '%s\n' "$members" | LC_ALL=C awk -v path="$2/SDKSettings.json" '
    {sub(/^\.\//, "")}
    $0==path {found=1}
    END{exit !found}
  '
)
json="$( [ -z "$ARCH" ] || shipyard_sdk_settings_json "$ARCH" || true)"
if [ -n "$json" ] && [ -f "$SDK/SDKSettings.json" ] && [ ! -L "$SDK/SDKSettings.json" ] \
  && printf '%s\n' "$json" | cmp -s - "$SDK/SDKSettings.json";then
  rc=0
  archive_has_sdk_settings "$CACHE/$3" "$4" "$2" || rc=$?
  case "$rc" in
    0) json= ;;
    1) rm -f "$SDK/SDKSettings.json" || { echo "fetch_sdk: cannot remove the stale SDKSettings.json from $SDK" >&2; exit 1; } ;;
    *) echo "fetch_sdk: cannot verify the origin of SDKSettings.json in $SDK" >&2; exit 1 ;;
  esac
fi
if [ "${MAVERICKS_SDK_SETTINGS_JSON:-}" = 1 ] && [ -n "$json" ]; then
  SIB="$CACHE/with-sdk-settings-json"
  case "$SDK" in
    /*) pinned_root=$SDK ;;
    *) pinned_root="$(pwd -P)/$SDK" ;;
  esac
  overlay="$SIB/$4"
  # spec: tests/fetch-sdk-test.sh -- compare entries without splitting paths, and allow only the generated metadata to be a regular file.
  sibling_ok() (
    [ -d "$overlay" ] && [ ! -L "$overlay" ] || exit 1
    [ -f "$overlay/SDKSettings.json" ] && [ ! -L "$overlay/SDKSettings.json" ] \
      && printf '%s\n' "$json" | cmp -s - "$overlay/SDKSettings.json" || exit 1
    for entry in "$pinned_root"/* "$pinned_root"/.[!.]* "$pinned_root"/..?*;do
      [ -e "$entry" ] || [ -L "$entry" ] || continue
      name="${entry##*/}"
      [ "$name" != SDKSettings.json ] || continue
      [ -L "$overlay/$name" ] && [ "$(readlink "$overlay/$name")" = "$entry" ] || exit 1
    done
    for entry in "$overlay"/* "$overlay"/.[!.]* "$overlay"/..?*;do
      [ -e "$entry" ] || [ -L "$entry" ] || continue
      name="${entry##*/}"
      [ "$name" = SDKSettings.json ] || [ -e "$pinned_root/$name" ] || [ -L "$pinned_root/$name" ] || exit 1
    done
  )
  # spec: tests/fetch-sdk-test.sh -- serialize overlay repairs and restore the previous complete directory if publication fails.
  publish_sibling() (
    mkdir -p "$SIB" || exit 1
    lock="$SIB/.mav-overlay.lock"
    shipyard_lock_take "$lock" "$((${SHIPYARD_FETCH_LOCK_TRIES:-120} - 1))" || {
      echo "fetch_sdk: SDK overlay lock is held at $lock" >&2
      exit 1
    }
    stage=
    finish_overlay() {
      rc=$?
      if [ -n "$stage" ] && { [ -e "$stage/old" ] || [ -L "$stage/old" ]; } \
        && [ ! -e "$overlay" ] && [ ! -L "$overlay" ];then
        if ! mv "$stage/old" "$overlay";then
          echo "fetch_sdk: could not restore the previous overlay from $stage/old" >&2
          stage=
          rc=1
        fi
      fi
      if [ -n "$stage" ] && ! rm -rf "$stage";then
        echo "fetch_sdk: could not remove the overlay staging directory $stage" >&2
        rc=1
      fi
      shipyard_lock_release "$lock" || rc=1
      exit "$rc"
    }
    trap finish_overlay EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    sibling_ok && exit 0
    stage="$(mktemp -d "$SIB/.new.XXXXXX")" || exit 1
    mkdir "$stage/new" || exit 1
    for entry in "$pinned_root"/* "$pinned_root"/.[!.]* "$pinned_root"/..?*;do
      [ -e "$entry" ] || [ -L "$entry" ] || continue
      name="${entry##*/}"
      [ "$name" != SDKSettings.json ] || continue
      ln -s "$entry" "$stage/new/$name" || exit 1
    done
    printf '%s\n' "$json" > "$stage/new/SDKSettings.json" && chmod 644 "$stage/new/SDKSettings.json" || {
      echo "fetch_sdk: cannot write SDKSettings.json into $SIB" >&2
      exit 1
    }
    if [ -e "$overlay" ] || [ -L "$overlay" ];then
      mv "$overlay" "$stage/old" || exit 1
    fi
    mv "$stage/new" "$overlay" || {
      echo "fetch_sdk: cannot publish the SDK overlay at $overlay" >&2
      exit 1
    }
  )
  sibling_ok || publish_sibling
  SDK="$SIB/$4"
fi
echo "$SDK"
