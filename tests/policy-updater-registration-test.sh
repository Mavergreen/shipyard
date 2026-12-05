#!/bin/sh
# platform: host-agnostic -- unsupported and unregistered subjects must stop before any LaunchServices lookup.
# spec: scripts/policy/inspect-updater-registration.sh -- withhold evidence for an unsupported host or unknown product.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-registration-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
expected='requires native Mavericks'
case "$(uname -s)" in
  Darwin)
    # platform: guarded macOS-only call -- the actual host version selects the expected refusal.
    case "$(/usr/bin/sw_vers -productVersion)" in
      10.9|10.9.*)expected='unknown registered product';;
    esac;;
esac
status=0
sh "$here/scripts/policy/inspect-updater-registration.sh" unknown-updater-product "$w/report" > "$w/out" 2> "$w/error" || status=$?
if [ "$status" != 2 ] || [ -e "$w/report" ] || ! grep -Fq "$expected" "$w/error";then
  cat "$w/error" >&2
  printf 'FAIL: expected exit 2 and no report when the observer %s\n' "$expected" >&2
  exit 1
fi
printf 'PASS: policy-updater-registration\n'
