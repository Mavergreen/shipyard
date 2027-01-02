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
# spec: tests/base-promotion-test.sh -- Installer runs the product's preinstall before this script, so a
#       nonzero exit leaves the product unlinked. Fail only when the helper itself cannot be installed.
fail() { echo "mavergreen-base: $1" >&2; exit 1; }
warn() { echo "mavergreen-base: $1" >&2; }
numeric() { case "$1" in ''|*[!0-9.]*|.*|*.|*..*) return 1 ;; esac; }
helper_version() {
  _v="$(LC_ALL=C sed -n 's/^MAVERGREEN_VERSION="\([0-9.]*\)"$/\1/p' "$1" 2>/dev/null)" || return 1
  numeric "$_v" && printf '%s\n' "$_v"
}
tmp=""
trap 'if [ -n "$tmp" ]; then rm -f "$tmp"; fi' EXIT
publish() {  # MODE DEST, content on stdin: replace DEST by rename
  [ ! -d "$2" ] && mkdir -p "${2%/*}" && tmp="$(mktemp "${2%/*}/.${2##*/}.new.XXXXXX")" &&
    cat > "$tmp" && chmod "$1" "$tmp" && mv -f "$tmp" "$2" && { tmp=""; return 0; }
  if [ -n "$tmp" ]; then rm -f "$tmp"; fi
  tmp=""
  return 1
}
set_marker() {
  printf '%s\n' "$1" | publish 644 "$marker" || warn "could not write $marker"
}
unstage() { rm -rf "$S" || warn "could not remove $S"; }
helper="$R/usr/local/bin/mavergreen"
paths="$R/etc/paths.d/mavergreen"
manpaths="$R/etc/manpaths.d/mavergreen"
marker="$R/usr/local/mavergreen/.base/installed-version"
[ ! -e "$helper" ] || [ -f "$helper" ] || fail "invalid destination: $helper"
cur=""
if [ -f "$marker" ]; then cur="$(cat "$marker" 2>/dev/null)" || cur=""; fi

# spec: tests/base-promotion-test.sh -- the helper's stamp decides, read without running it; the marker
#       can be stale. A helper with no stamp is as old as the marker says, and is replaced if it says nothing.
stamp=""
if [ -s "$helper" ]; then stamp="$(helper_version "$helper")" || stamp=""; fi
if [ -n "$stamp" ] && newer "$stamp" "$V"; then
  # spec: tests/base-promotion-test.sh -- bases up to 1.0.1315 compare only the marker, so a wrong one
  #       lets an older package downgrade this helper.
  if [ "$cur" != "$stamp" ]; then
    [ -z "$cur" ] || numeric "$cur" ||
      warn "malformed installed-version marker; keeping newer helper $stamp (incoming $V)"
    set_marker "$stamp"
  fi
  if [ ! -x "$helper" ] && ! chmod 755 "$helper"; then
    warn "could not make $helper executable; leaving $S for the product to link with"
    exit 0
  fi
  unstage
  exit 0
fi
if [ -z "$stamp" ] && [ -s "$helper" ] && [ -x "$helper" ] && numeric "$cur" && newer "$cur" "$V"; then
  warn "cannot read the version of $helper; keeping it as $cur (incoming $V)"
  unstage
  exit 0
fi

current=no
if [ "$stamp" = "$V" ] && [ -x "$helper" ]; then current=yes; fi
if [ "$current" = yes ] && [ ! -e "$S" ]; then exit 0; fi
if [ "$current" = no ] || ! cmp -s "$S/mavergreen" "$helper"; then
  bad=""
  if [ ! -f "$S/mavergreen" ] || [ -L "$S/mavergreen" ]; then bad="invalid staged file: $S/mavergreen"
  elif [ "$(helper_version "$S/mavergreen")" != "$V" ]; then bad="staged helper does not match $V"
  elif ! publish 755 "$helper" < "$S/mavergreen"; then bad="could not install $helper"
  fi
  if [ -n "$bad" ]; then
    [ "$current" = yes ] || fail "$bad"
    warn "$bad; keeping the installed $V"
  fi
fi
[ "$cur" = "$V" ] || set_marker "$V"
for f in paths manpaths; do
  case "$f" in paths) dest="$paths" ;; *) dest="$manpaths" ;; esac
  if [ -f "$S/$f" ] && [ ! -L "$S/$f" ]; then
    cmp -s "$S/$f" "$dest" || publish 644 "$dest" < "$S/$f" || warn "could not write $dest"
  else
    warn "invalid staged file: $S/$f"
  fi
done
unstage
