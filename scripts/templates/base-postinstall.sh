#!/bin/sh
# spec: tests/base-component-test.sh -- a failed install must keep the staged payload and the prior version.
set -e
[ -n "${3:-}" ] || { echo "mavergreen-base: no target volume; installing nothing" >&2; exit 1; }
R="${3%/}"
V="@MAVERGREEN_VERSION@"
S="$R/usr/local/mavergreen/.base/$V"
@MAVERGREEN_VERCMP@
cur="$(cat "$R/usr/local/mavergreen/.base/installed-version" 2>/dev/null || true)"
case "$cur" in ''|*[!0-9.]*|.*|*.|*..*) cur="" ;; esac
if [ ! -x "$R/usr/local/bin/mavergreen" ] || [ -z "$cur" ] || [ "$(ver_cmp "$V" "$cur")" = 1 ]; then
  [ -f "$S/mavergreen" ] || { echo "mavergreen-base: no staged helper at $S" >&2; exit 1; }
  mkdir -p "$R/usr/local/bin" "$R/etc/paths.d" "$R/etc/manpaths.d"
  cp "$S/mavergreen" "$R/usr/local/bin/mavergreen.new"
  chmod 755 "$R/usr/local/bin/mavergreen.new"
  mv -f "$R/usr/local/bin/mavergreen.new" "$R/usr/local/bin/mavergreen"
  cp "$S/paths" "$R/etc/paths.d/mavergreen"
  cp "$S/manpaths" "$R/etc/manpaths.d/mavergreen"
  printf '%s\n' "$V" > "$R/usr/local/mavergreen/.base/installed-version"
fi
rm -rf "$S"
exit 0
