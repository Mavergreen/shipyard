#!/bin/sh
# platform: host-agnostic -- stevedore lints and reads back the manifest it writes
#   usage: render-manifest.sh --stage ROOT --product P --name N --version V [--group G] [--line L]
#            [--exclude REL|DIR/]... [--replaces ABS=REL]... [--generated REL]... [--has-updater]
#            [--requires SHORT[>=VERSION]]... [--requires-on-host ARCH:SHORT[>=VERSION]]... [--slim-host GLOB]...
#          render-manifest.sh --validate-slim-host GLOB checks a declaration used by package conformance.
#          Writes ROOT/usr/local/mavergreen/P/mavergreen.plist. Run it LAST: `outside` is read from
#          whatever is staged at that moment.
#          --exclude REL is written verbatim to `exports-exclude`. A REL ending in / names a directory: the helper keeps
#          everything under it out of the farm. A REL that is empty, starts with /, has an empty, . or .. component is
#          refused with exit 2; one that matches nothing staged is not an error.
#          --requires entries are written verbatim, in order, as the manifest's `requires` array; stage_product.sh validates them.
#          --requires-on-host entries likewise, as `requires-on-host`; the key is absent when there are none.
#          --slim-host GLOB (repeatable) is written verbatim as `slim-host`: the host programs and the libraries they load, the only
#          files `mavergreen slim apply` thins. A GLOB that starts with /, has a . or .. component, or is
#          only *, ? and / is refused with exit 2. The key is absent when there are none, and such a product is never slimmed.
#          A GLOB matches path by path component: it matches only a path with as many components, each matched by sh `case`,
#          so * and ? never match / and there is no **; lib/*.dylib reaches lib/libfoo.dylib but not lib/rustlib/x/libstd.dylib.
#          A library that output links against is target payload even when host programs load it too (openssl's lib/*.dylib),
#          and is never slimmed: such a product declares only its programs.
#          With --has-updater the manifest's appcast is the product's feed, from scripts/product-names; else empty.
# spec: tests/render-manifest-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/registry-lookup.sh"
ST=""; P=""; NAME=""; VER=""; G=""; L=""; AC=""; HASUPD=""; EXCL=""; REPL=""; GEN=""; REQS=""; REQHS=""; SHOST=""
nl='
'
slim_host_ok() {
  case "$1" in
    ''|/*|*/|*//*|*'**'*|*'
'*) return 1 ;;
  esac
  case "/$1/" in *"/./"*|*"/../"*) return 1 ;; esac
  case "$1" in *[!*?/]*) return 0 ;; esac
  return 1
}
if [ "${1-}" = --validate-slim-host ];then
  [ $# = 2 ] || exit 2
  slim_host_ok "$2"
  exit $?
fi
dotty() { case "/$1/" in *"/./"*|*"/../"*) return 0 ;; esac; return 1; }
xesc() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
xstring() { printf '  <key>%s</key>\n  <string>%s</string>\n' "$(xesc "$1")" "$(xesc "$2")"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --stage) ST="${2%/}"; shift 2 ;;
    --product) P="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --version) VER="$2"; shift 2 ;;
    --group) G="$2"; shift 2 ;;
    --line) L="$2"; shift 2 ;;
    --appcast) echo "render-manifest: --appcast is derived from shipyard's scripts/product-names; stop passing it" >&2; exit 2 ;;
    --has-updater) HASUPD=1; shift ;;
    --exclude)
      case "$2" in
        ''|/*) echo "render-manifest: --exclude wants a tree-relative path, got '$2'" >&2; exit 2 ;;
        *"$nl"*) echo "render-manifest: --exclude may not contain a newline: $2" >&2; exit 2 ;;
        *//*) echo "render-manifest: --exclude may not have an empty segment: $2" >&2; exit 2 ;;
      esac
      if dotty "$2"; then echo "render-manifest: --exclude has a . or .. component: $2" >&2; exit 2; fi
      EXCL="$EXCL$2$nl"; shift 2 ;;
    --replaces)
      case "$2" in
        /*=?*) : ;;
        *) echo "render-manifest: --replaces wants /abs/path=tree/path, got $2" >&2; exit 2 ;;
      esac
      _abs="${2%%=*}"; _rel="${2#*=}"
      if dotty "$_abs"; then echo "render-manifest: --replaces key has a . or .. component: $2" >&2; exit 2; fi
      case "$_rel" in /*) echo "render-manifest: --replaces value must not be absolute: $2" >&2; exit 2 ;; esac
      if dotty "$_rel"; then echo "render-manifest: --replaces value has a . or .. component: $2" >&2; exit 2; fi
      REPL="$REPL$2$nl"; shift 2 ;;
    --generated)
      case "$2" in
        ''|/*) echo "render-manifest: --generated wants a /-relative path, got '$2'" >&2; exit 2 ;;
        *"$nl"*) echo "render-manifest: --generated may not contain a newline: $2" >&2; exit 2 ;;
        */|*//*) echo "render-manifest: --generated may not end in / or have an empty segment: $2" >&2; exit 2 ;;
        usr/local/mavergreen|usr/local/mavergreen/*) echo "render-manifest: --generated may not name anything under usr/local/mavergreen: $2" >&2; exit 2 ;;
      esac
      if dotty "$2"; then echo "render-manifest: --generated has a . or .. component: $2" >&2; exit 2; fi
      GEN="$GEN$2$nl"; shift 2 ;;
    --requires) REQS="$REQS$2$nl"; shift 2 ;;
    --requires-on-host) REQHS="$REQHS$2$nl"; shift 2 ;;
    --slim-host)
      slim_host_ok "$2" || { echo "render-manifest: --slim-host wants a relative glob without recursive or dot components that names host payload, got '$2'" >&2; exit 2; }
      SHOST="$SHOST$2$nl"; shift 2 ;;
    *) echo "render-manifest: unknown option $1" >&2; exit 2 ;;
  esac
done
[ -n "$ST" ] && [ -n "$P" ] && [ -n "$NAME" ] && [ -n "$VER" ] || { echo "render-manifest: need --stage --product --name --version" >&2; exit 2; }
registry_need render-manifest identifier "$P"; ID="$REG_V"
if [ -n "$HASUPD" ]; then
  registry_need render-manifest feed "$P"; AC="$REG_V"
fi
case "${G:-$P}" in *[!a-z0-9-]*|-*) echo "render-manifest: bad group ${G:-$P}" >&2; exit 2 ;; esac
case "$L" in *[!0-9a-z.-]*) echo "render-manifest: bad line $L" >&2; exit 2 ;; esac
T="$ST/usr/local/mavergreen/$P"; M="$T/mavergreen.plist"
mkdir -p "$T"
# spec: tests/stage-product-test.sh -- stage_product places the updater before this inventory is read.
staged_paths=$(cd "$ST" && find . \( -type f -o -type l \)) ||
  { echo 'render-manifest: cannot enumerate staged files' >&2;exit 2; }
w=$(mktemp -d "${TMPDIR:-/tmp}/render-manifest.XXXXXX")
pending=;finished=0
trap 'status=$?; rm -rf "$w"; [ -z "$pending" ] || rm -rf "$pending"
  if [ "$status" = 0 ] && [ "$finished" != 1 ];then exit 2;fi
  exit "$status"' EXIT
[ -z "$staged_paths" ] || printf '%s\n' "$staged_paths" > "$w/staged"
[ -e "$w/staged" ] || : > "$w/staged"
LC_ALL=C awk -v product_prefix="usr/local/mavergreen/$P/" -f "$SELF/lib/manifest-outside.awk" "$w/staged" > "$w/outside-unsorted"
LC_ALL=C sort -u "$w/outside-unsorted" > "$w/outside"
# spec: tests/render-manifest-test.sh -- keep a failed readback private and publish within the same directory.
pending=$(mktemp -d "$T/.manifest.XXXXXX") || exit 2
candidate=$pending/mavergreen.plist
{
  cat <<'PLIST_HEADER'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
PLIST_HEADER
  xstring identifier "$ID"
  xstring name "$NAME"
  xstring product "$P"
  xstring group "${G:-$P}"
  xstring line "$L"
  xstring version "$VER"
  xstring appcast "$AC"
  printf '  <key>exports-exclude</key>\n  <array>\n'
  printf '%s' "$EXCL" | while IFS= read -r e; do [ -n "$e" ] || continue; printf '    <string>%s</string>\n' "$(xesc "$e")"; done
  printf '  </array>\n'
  printf '  <key>replaces</key>\n  <dict>\n'
  printf '%s' "$REPL" | while IFS= read -r r; do
    [ -n "$r" ] || continue
    printf '    <key>%s</key>\n    <string>%s</string>\n' "$(xesc "${r%%=*}")" "$(xesc "${r#*=}")"
  done
  printf '  </dict>\n'
  printf '  <key>generated</key>\n  <array>\n'
  printf '%s' "$GEN" | while IFS= read -r g; do [ -n "$g" ] || continue; printf '    <string>%s</string>\n' "$(xesc "$g")"; done
  printf '  </array>\n'
  if [ -n "$REQS" ]; then
    printf '  <key>requires</key>\n  <array>\n'
    printf '%s' "$REQS" | while IFS= read -r q; do [ -n "$q" ] || continue; printf '    <string>%s</string>\n' "$(xesc "$q")"; done
    printf '  </array>\n'
  fi
  if [ -n "$REQHS" ]; then
    printf '  <key>requires-on-host</key>\n  <array>\n'
    printf '%s' "$REQHS" | while IFS= read -r q; do [ -n "$q" ] || continue; printf '    <string>%s</string>\n' "$(xesc "$q")"; done
    printf '  </array>\n'
  fi
  if [ -n "$SHOST" ]; then
    printf '  <key>slim-host</key>\n  <array>\n'
    printf '%s' "$SHOST" | while IFS= read -r q; do [ -n "$q" ] || continue; printf '    <string>%s</string>\n' "$(xesc "$q")"; done
    printf '  </array>\n'
  fi
  printf '  <key>outside</key>\n  <array>\n'
  while IFS= read -r o; do printf '    <string>%s</string>\n' "$(xesc "$o")"; done < "$w/outside"
  printf '  </array>\n</dict>\n</plist>\n'
} > "$candidate"
STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")"
"$STEVEDORE" plist xml1 "$candidate" >/dev/null || { echo "render-manifest: $M is not a valid plist after writing" >&2; exit 1; }
verify() {
  _got="$("$STEVEDORE" plist get "$candidate" "$1" 2>/dev/null)" || { echo "render-manifest: could not read back :$1 after writing $M" >&2; exit 1; }
  [ "$_got" = "$2" ] || { echo "render-manifest: :$1 did not round-trip through $M" >&2; exit 1; }
}
verify identifier "$ID"
verify name "$NAME"
verify product "$P"
verify group "${G:-$P}"
verify line "$L"
verify version "$VER"
verify appcast "$AC"

if [ -e "$M" ] || [ -L "$M" ]; then
  [ -f "$M" ] && [ ! -L "$M" ] || { echo "render-manifest: $M must be a regular file" >&2;exit 2; }
fi
mv -f "$candidate" "$M" || exit 2
finished=1
