#!/bin/sh
set -eu
[ -n "${3:-}" ] || { echo "mavergreen-base: no target volume; installing nothing" >&2; exit 1; }
R="${3%/}"
V="@MAVERGREEN_VERSION@"
S="$R/usr/local/mavergreen/.base/$V"
newer() {
  _a="$1"; _b="$2"
  while [ -n "$_a$_b" ]; do
    _x="${_a%%.*}"; _y="${_b%%.*}"
    [ "${_x:-0}" -gt "${_y:-0}" ] && return 0
    [ "${_x:-0}" -lt "${_y:-0}" ] && return 1
    case "$_a" in *.*) _a="${_a#*.}" ;; *) _a="" ;; esac
    case "$_b" in *.*) _b="${_b#*.}" ;; *) _b="" ;; esac
  done
  return 1
}
fail() { echo "mavergreen-base: $1" >&2; exit 1; }
regular_or_missing() {
  [ ! -e "$1" ] || [ -f "$1" ] || fail "invalid destination: $1"
}
helper_version() {
  stamp="$(LC_ALL=C sed -n 's/^MAVERGREEN_VERSION="\([0-9.]*\)"$/\1/p' "$1")" || fail "cannot read $1"
  case "$stamp" in
    ''|*[!0-9.]*|.*|*.|*..*) fail "cannot determine helper version at $1; move that file aside, then install again" ;;
  esac
  printf '%s\n' "$stamp"
}
helper="$R/usr/local/bin/mavergreen"
paths="$R/etc/paths.d/mavergreen"
manpaths="$R/etc/manpaths.d/mavergreen"
marker="$R/usr/local/mavergreen/.base/installed-version"
regular_or_missing "$marker"
regular_or_missing "$helper"
stamp=""
cur=""
if [ -f "$marker" ]; then cur="$(cat "$marker")"; fi

# spec: tests/base-promotion-test.sh -- a failed older installer can leave the
#       marker ahead of the helper. Read the stamp without running target code.
if [ -f "$helper" ]; then
  if [ -x "$helper" ]; then
    stamp="$(helper_version "$helper")"
  else
    stamp="$(helper_version "$helper" 2>/dev/null)" || stamp=""
  fi
  if [ -n "$stamp" ] && newer "$stamp" "$V"; then
    case "$cur" in
      *[!0-9.]*|.*|*.|*..*)
        # spec: tests/base-promotion-test.sh -- never exit nonzero here: Installer has already run the
        #       product's preinstall, so a failure leaves the product unlinked.
        echo "mavergreen-base: malformed installed-version marker; keeping newer helper $stamp (incoming $V)" >&2
        fixed=""
        { fixed="$(mktemp "$marker.new.XXXXXX")" && printf '%s\n' "$stamp" > "$fixed" &&
          chmod 644 "$fixed" && mv -f "$fixed" "$marker"; } || {
          if [ -n "$fixed" ]; then rm -f "$fixed"; fi
          echo "mavergreen-base: could not rewrite $marker" >&2
        } ;;
    esac
    [ -x "$helper" ] || chmod 755 "$helper"
    rm -rf "$S"
    exit 0
  fi
fi

regular_or_missing "$paths"
regular_or_missing "$manpaths"
if [ ! -e "$S" ] && [ "$stamp" = "$V" ] && [ "$cur" = "$V" ] &&
   [ -x "$helper" ] && [ -f "$paths" ] && [ -f "$manpaths" ]; then
  exit 0
fi
for src in "$S/mavergreen" "$S/paths" "$S/manpaths"; do
  [ -f "$src" ] && [ ! -L "$src" ] || fail "invalid staged file: $src"
done
[ "$(helper_version "$S/mavergreen")" = "$V" ] || fail "staged helper does not match $V"
if [ "$stamp" = "$V" ] && [ "$cur" = "$V" ] && [ -x "$helper" ] &&
   cmp -s "$S/mavergreen" "$helper" &&
   cmp -s "$S/paths" "$paths" && cmp -s "$S/manpaths" "$manpaths"; then
  rm -rf "$S"
  exit 0
fi
mkdir -p "${helper%/*}" "${paths%/*}" "${manpaths%/*}"
new_helper=""; new_paths=""; new_manpaths=""; new_marker=""
cleanup() {
  for tmp in "$new_helper" "$new_paths" "$new_manpaths" "$new_marker"; do
    if [ -n "$tmp" ]; then rm -f "$tmp"; fi
  done
}
trap cleanup EXIT
new_helper="$(mktemp "$helper.new.XXXXXX")"
new_paths="$(mktemp "${paths%/*}/.mavergreen.new.XXXXXX")"
new_manpaths="$(mktemp "${manpaths%/*}/.mavergreen.new.XXXXXX")"
new_marker="$(mktemp "$marker.new.XXXXXX")"
cp "$S/mavergreen" "$new_helper"
chmod 755 "$new_helper"
cp "$S/paths" "$new_paths"
cp "$S/manpaths" "$new_manpaths"
printf '%s\n' "$V" > "$new_marker"
chmod 644 "$new_paths" "$new_manpaths" "$new_marker"

# spec: tests/base-promotion-test.sh -- publish the marker last. A failed
#       rename may leave earlier files updated, so equal versions must retry.
mv -f "$new_paths" "$paths"
mv -f "$new_manpaths" "$manpaths"
mv -f "$new_helper" "$helper"
mv -f "$new_marker" "$marker"
rm -rf "$S"
