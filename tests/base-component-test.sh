#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/build-base-component.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/base-component.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
V="$w/vol"
stage() {  # $1 version: lay down what the payload would, then run its postinstall
  mkdir -p "$V/usr/local/mavergreen/.base/$1"
  sed "s/@MAVERGREEN_VERSION@/$1/" "$here/../scripts/mavergreen.sh" > "$V/usr/local/mavergreen/.base/$1/mavergreen"
  printf '/usr/local/mavergreen/bin\n/usr/local/mavergreen/sbin\n' > "$V/usr/local/mavergreen/.base/$1/paths"
  printf '/usr/local/mavergreen/share/man\n' > "$V/usr/local/mavergreen/.base/$1/manpaths"
  sh "$S" --emit-postinstall "$w/post-$1" --version "$1"
  sh "$w/post-$1" /fake.pkg "$V/" "$V/"
}
stage 1.0.9
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.0.9 ] || fail "a first install puts the helper in /usr/local/bin"
[ "$(cat "$V/etc/paths.d/mavergreen")" = "$(printf '/usr/local/mavergreen/bin\n/usr/local/mavergreen/sbin')" ] || fail "paths.d names both farm bin dirs"
[ -f "$V/etc/manpaths.d/mavergreen" ] || fail "manpaths.d is installed"
[ ! -e "$V/usr/local/mavergreen/.base/1.0.9" ] || fail "the staged copy is cleared"
stage 1.0.10
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.0.10 ] || fail "1.0.10 is newer than 1.0.9 -- the comparison is numeric, not lexical"
stage 1.0.9
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.0.10 ] || fail "an older product installer must never downgrade the helper"
[ ! -e "$V/usr/local/mavergreen/.base/1.0.9" ] || fail "a skipped older base still clears its staged copy"
printf 'garbage\n' > "$V/usr/local/mavergreen/.base/installed-version"
out="$(stage 1.0.9 2>&1)"
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.0.9 ] || fail "a non-numeric installed-version must be treated as missing, not compared -- an older base still installs over it"
[ "$(cat "$V/usr/local/mavergreen/.base/installed-version")" = 1.0.9 ] || fail "installed-version is rewritten after installing over a non-numeric value"
case "$out" in *"integer expression expected"*) fail "a non-numeric installed-version must not reach the numeric comparison: $out" ;; esac
rm "$V/usr/local/bin/mavergreen"; stage 1.0.9
[ -x "$V/usr/local/bin/mavergreen" ] || fail "a missing helper is reinstalled even from an older base"
rm -r "$V/etc/paths.d"
touch "$V/etc/paths.d"
if stage 1.0.11 > "$w/blocked-install" 2>&1; then
  fail "a blocked paths.d directory must fail the base install"
fi
[ "$(cat "$V/usr/local/mavergreen/.base/installed-version")" = 1.0.9 ] ||
  fail "a failed base install must not advance the installed version"
[ -f "$V/usr/local/mavergreen/.base/1.0.11/mavergreen" ] ||
  fail "a failed base install must keep the staged helper for retry"
rm "$V/etc/paths.d"
sh "$w/post-1.0.11" /fake.pkg "$V/" "$V/"
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.0.11 ] ||
  fail "retrying after fixing paths.d must install the staged version"
stage 1.184467440737095516150
stage 1.184467440737095516151
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.184467440737095516151 ] ||
  fail "large dotted numbers must compare without integer overflow or rounding"
stage 1.184467440737095516150
[ "$(sh "$V/usr/local/bin/mavergreen" version)" = 1.184467440737095516151 ] ||
  fail "a large older version must not overwrite a newer helper"
out="$(sh "$w/post-1.0.9" 2>&1)" && fail "no target volume must fail rather than assume /: $out"
sh "$S" --out "$w/x.pkg" --version 'v1.0' 2>/dev/null && fail "a non-numeric version must be refused -- the compare is numeric"
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || fail "fetch_stevedore.sh failed -- the pkg block is the only gate for this seam, so it cannot be skipped"
sh "$S" --version 1.0.9 --out "$w/base.pkg" >/dev/null 2>&1 || fail "the component must build"
"$SD" expand "$w/base.pkg" "$w/x"
grep -q 'identifier="dev.mavergreen.base"' "$w/x/PackageInfo" || fail "the component is dev.mavergreen.base"
helper_path=./usr/local/mavergreen/.base/1.0.9/mavergreen
sh "$here/../scripts/pkg_read.sh" list "$w/base.pkg" dev.mavergreen.base > "$w/payload-list"
awk -F '\t' -v helper="$helper_path" '$1 == helper { found=1 } END { exit !found }' "$w/payload-list" ||
  fail "the payload stages the helper under .base/<version>/"
sh "$here/../scripts/pkg_read.sh" payload "$w/base.pkg" dev.mavergreen.base "$w/extracted" "$helper_path" ||
  fail "could not extract the built helper"
built="$w/extracted/$helper_path"
[ -f "$built" ] || fail "the built helper was not extracted"
grep -q '^\. .*lib/host-arch\.sh"' "$built" && fail "the built helper must not source lib/host-arch.sh: it is one file"
grep -q '^mavergreen_host_arch()' "$built" || fail "the built helper defines mavergreen_host_arch()"
SHIPYARD_VERSION=7.7.7 sh "$S" --emit-postinstall "$w/post-env" \
  || fail "with no installed config, SHIPYARD_VERSION names the base's version (install@v1 exports it on Linux, where the action's checkout has no .git)"
grep -q '7\.7\.7' "$w/post-env" || fail "the emitted postinstall carries SHIPYARD_VERSION's version"
echo "PASS: base-component"
