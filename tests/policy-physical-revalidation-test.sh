#!/bin/sh
# platform: host-agnostic -- the refusal checks do not execute any package bytes.
# spec: scripts/policy/recaulk-physical-revalidation.sh -- reject an unsupported host, model or changed package before running either producer.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/physical-revalidation-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
printf 'unselected package bytes\n' > "$w/package.pkg"
digest=0000000000000000000000000000000000000000000000000000000000000000
check() {
  rc=0
  sh "$here/scripts/policy/recaulk-physical-revalidation.sh" "$w/package.pkg" "$digest" \
    --confirmed-physical-model "$1" "$w/report" > "$w/log" 2>&1 || rc=$?
  if [ "$rc" != 2 ] || [ -e "$w/report" ] || ! grep -Fq "$2" "$w/log";then
    cat "$w/log" >&2
    printf 'FAIL: expected no report and exit 2 for %s\n' "$2" >&2
    exit 1
  fi
}
case "$(uname -s)" in
  Darwin)
    # platform: guarded macOS-only call -- real host version determines which refusal is expected.
    case "$(/usr/bin/sw_vers -productVersion)" in
      10.9|10.9.*)
        model=$(/usr/sbin/sysctl -n hw.model)
        check NoSuchModel99,1 'observed model differs from operator confirmation'
        check "$model" 'selected package SHA-256 differs';;
      *)check MacPro6,1 'requires native Mavericks';;
    esac;;
  *)check MacPro6,1 'requires native Mavericks';;
esac
printf 'PASS: policy-physical-revalidation\n'
