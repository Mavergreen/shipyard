#!/bin/sh
# platform: host-agnostic
# spec: tests/assert_appcast_upgradeable.bats -- prove the shared release key strictly advances over previous release tags.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)"
. "$SELF/lib.sh"          # comparison_key(), numeric(), ver_cmp()

APPCAST=""; VER=""; GLOB=""; TAG_GLOB=""
while [ $# -gt 0 ]; do
  case "$1" in
    --appcast) APPCAST="$2"; shift 2;;
    --version) VER="$2"; shift 2;;
    --upstream-glob) GLOB="$2"; shift 2;;
    --tag-glob) TAG_GLOB="$2"; shift 2;;
    *) echo "assert_appcast_upgradeable: unknown arg: $1" >&2; exit 2;;
  esac
done
[ -n "$APPCAST" ] && [ -n "$VER" ] || { echo "assert_appcast_upgradeable: need --appcast --version" >&2; exit 2; }
[ -z "$GLOB" ] || [ -z "$TAG_GLOB" ] \
  || { echo "assert_appcast_upgradeable: --upstream-glob or --tag-glob, not both" >&2; exit 2; }
[ -f "$APPCAST" ] || { echo "assert_appcast_upgradeable: no appcast: $APPCAST" >&2; exit 1; }

NEW="$(sed -n 's|.*<sparkle:version>\([^<]*\)</sparkle:version>.*|\1|p' "$APPCAST" | head -1)"
[ -n "$NEW" ] || { echo "assert_appcast_upgradeable: no <sparkle:version> in $APPCAST" >&2; exit 1; }
if ! numeric "$NEW"; then
  echo "assert_appcast_upgradeable: <sparkle:version> '$NEW' is not purely dotted-numeric -- outside SUStandardVersionComparator's orderable domain" >&2
  exit 1
fi

pattern="*-mavericks.*"; [ -z "$GLOB" ] || pattern="${GLOB}-mavericks.*"
[ -z "$TAG_GLOB" ] || pattern="$TAG_GLOB"
if ! tags="$(git tag --list "$pattern" 2>/dev/null)"; then
  echo "assert_appcast_upgradeable: cannot list git tags (not a checkout?) -- run where the release tags live; refusing to skip silently" >&2
  exit 1
fi

PREV_TAG=""; PREV=""
for t in $tags; do
  [ "$t" = "$VER" ] && continue
  # spec: tests/assert_appcast_upgradeable.bats "default scope still skips a stray v-prefixed twin"
  #       -- the leading "v" is stripped only under --tag-glob; legacysupport really has
  #       v1.5.2-mavericks.1 beside 1.5.2-mavericks.1, and the default scope must keep skipping it.
  if [ -n "$TAG_GLOB" ]; then k="${t#v}"; else k="$t"; fi
  # spec: tests/assert_appcast_upgradeable.bats -- predecessor tags use the appcast's comparison derivation, including OpenSSH pN.
  k="$(comparison_key "$k")" || exit 2
  numeric "$k" || continue
  if [ -z "$PREV" ] || [ "$(ver_cmp "$k" "$PREV")" = 1 ]; then PREV="$k"; PREV_TAG="$t"; fi
done

if [ -n "$PREV" ] && [ "$(ver_cmp "$NEW" "$PREV")" != 1 ];then
  echo "assert_appcast_upgradeable: sparkle:version $NEW does NOT order after previous $PREV (from tag $PREV_TAG) -- a client on $PREV_TAG would NOT see this as an upgrade" >&2
  exit 1
fi

release=$VER
[ -z "$TAG_GLOB" ] || release=${release#v}
expected=$(comparison_key "$release") || exit 2
if ! numeric "$expected";then
  echo "assert_appcast_upgradeable: release $VER comparison key '$expected' is not purely dotted-numeric" >&2
  exit 1
fi
if [ "$NEW" != "$expected" ];then
  echo "assert_appcast_upgradeable: sparkle:version $NEW does not match release $VER comparison key $expected" >&2
  exit 1
fi

if [ -z "$PREV" ]; then
  echo "assert_appcast_upgradeable: ok — sparkle:version $NEW is numeric; no previous release${GLOB:+ in line $GLOB}${TAG_GLOB:+ among tags matching $TAG_GLOB} to order against (first release)"
else
  echo "assert_appcast_upgradeable: ok — sparkle:version $NEW > previous $PREV (tag $PREV_TAG); a client on the previous release will see an update"
fi
