#!/bin/sh
# platform: host-agnostic
#   usage: kext_sig_exception.sh add PLIST BUNDLE_ID VERSION   add the entry, or replace its version
#          kext_sig_exception.sh remove PLIST BUNDLE_ID        remove it; absent is fine
#          PLIST is AppleKextExcludeList.kext/Contents/Info.plist on the target volume. 10.9's kextd
#          loads an unsigned kext from /Library/Extensions only when its bundle id is listed in that
#          file's OSKextSigExceptionList. Only that one <key>/<string> pair changes; every other byte
#          stays, and the file is replaced in one rename, mode 644. A plist that is not XML, or has no
#          OSKextSigExceptionList, is refused and left alone.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Kexts that load at boot"
set -eu
op="${1:-}"; P="${2:-}"; id="${3:-}"; ver="${4:-}"
case "$op" in
  add) [ -n "$id" ] && [ -n "$ver" ] || { echo "usage: kext_sig_exception.sh add PLIST BUNDLE_ID VERSION" >&2; exit 2; } ;;
  remove) [ -n "$id" ] || { echo "usage: kext_sig_exception.sh remove PLIST BUNDLE_ID" >&2; exit 2; } ;;
  *) echo "usage: kext_sig_exception.sh add|remove PLIST BUNDLE_ID [VERSION]" >&2; exit 2 ;;
esac
case "$id" in *[!A-Za-z0-9._-]*|.*|-*) echo "kext_sig_exception: bad bundle id '$id'" >&2; exit 2 ;; esac
case "$ver" in *[!A-Za-z0-9._+-]*) echo "kext_sig_exception: bad version '$ver'" >&2; exit 2 ;; esac
[ -f "$P" ] && [ ! -L "$P" ] || { echo "kext_sig_exception: $P must be a regular plist" >&2; exit 1; }
if [ -n "${MAVERGREEN_ROOT:-}" ]; then
  volume="$(CDPATH='' cd "$MAVERGREEN_ROOT" && pwd -P)" || exit 1
  parent="$(CDPATH='' cd "$(dirname "$P")" && pwd -P)" || exit 1
  case "$parent/" in
    "${volume%/}/"*) ;;
    *) echo "kext_sig_exception: $P plist parent resolves outside $volume" >&2; exit 1 ;;
  esac
fi
head -c 5 "$P" | grep -q '^<?xml' || { echo "kext_sig_exception: $P is not an XML plist; left alone" >&2; exit 1; }
tmp="$(mktemp "$P.shipyard.XXXXXX")" || exit 1
trap 'rm -f "$tmp"' EXIT
# spec: tests/kext-sig-exception-test.sh -- edit only the exact scalar pair in the top-level signature list.
awk -v op="$op" -v id="$id" -v ver="$ver" '
  BEGIN { target="<key>" id "</key>" }
  {
    text=$0
    sub(/^[ \t]*/, "", text)
    sub(/[ \t]*$/, "", text)
  }
  pending {
    if (text=="") { print; next }
    if (text !~ /^<string>[^<]*<\/string>$/) exit 3
    pending=0
    next
  }
  waiting && text!="<dict>" && text!="" { exit 3 }
  text=="<dict>" {
    depth++
    print
    if (waiting) {
      if (found++) exit 3
      list_depth=depth
      waiting=0
      if (op=="add") { print "\t\t" target; print "\t\t<string>" ver "</string>" }
    }
    next
  }
  text=="</dict>" {
    if (depth==list_depth) list_depth=0
    if (!depth) exit 3
    depth--
    print
    next
  }
  list_depth && depth==list_depth && index(text,target)==1 {
    value=substr(text,length(target)+1)
    sub(/^[ \t]*/, "", value)
    if (value=="") pending=1
    else if (value !~ /^<string>[^<]*<\/string>$/) exit 3
    next
  }
  depth==1 && text=="<key>OSKextSigExceptionList</key>" { waiting=1 }
  { print }
  END { if (found!=1 || pending || waiting || depth) exit 3 }
' "$P" > "$tmp" || { echo "kext_sig_exception: $P has no unambiguous XML OSKextSigExceptionList; left alone" >&2; exit 1; }
compare=0
cmp -s "$P" "$tmp" || compare=$?
case "$compare" in
  0) exit 0 ;;
  1) ;;
  *) echo "kext_sig_exception: cannot compare the prepared plist with $P" >&2; exit 1 ;;
esac
# platform: Apple's file is 644 root:wheel; the installer runs this as root, so the new file is root's too
chmod 644 "$tmp"
mv -f "$tmp" "$P"
trap - EXIT
