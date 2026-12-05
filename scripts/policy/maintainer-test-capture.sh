#!/bin/sh
# platform: host-agnostic
# usage: maintainer-test-capture.sh --root ROOT --previous COMMIT|none --version TAG --box BOX --out NEW_REPORT
# spec: tests/policy-maintainer-capture-test.sh -- bind post-release on-box tests to the exact Git tag and root-volume receipt.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 10 ] && [ "$1" = --root ] && [ "$3" = --previous ] && [ "$5" = --version ] &&
 [ "$7" = --box ] && [ "$9" = --out ] || exit 2
root=$(sh "$SELF/repository-root.sh" "$2") || exit 2
previous=$4;tag=$6;box=$8
fail() { printf 'maintainer-test-capture: %s\n' "$1" >&2;exit 2; }
printf '%s\n' "$tag" | awk 'NR==1 && /^v[0-9]+[.][0-9]+[.][0-9]+$/ {ok=1} END{exit NR!=1 || !ok}' ||
 fail 'use an exact Shipyard release tag'
[ "$(uname -s)" = Darwin ] || fail 'the maintainer tests require the selected Mac host'
# platform: guarded macOS-only call -- the machine is running Darwin.
os_version=$(/usr/bin/sw_vers -productVersion) || exit 2
hardware_arch=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$SELF/../lib/host-arch.sh"; mavergreen_host_arch) || exit 2
[ "$(uname -m)" = "$hardware_arch" ] || fail 'use a shell running the physical host architecture'
printf '%s\n' "$os_version" | awk -v box="$box" -v arch="$hardware_arch" '
 NR==1 && /^[0-9]+([.][0-9]+)*$/ {
  if(box=="10.9")ok=(arch=="x86_64" && $0~/^10[.]9([.][0-9]+)?$/)
  else if(box=="golden-gate")ok=($0+0>=11 && arch~/^(x86_64|arm64)$/)
 }
 END{exit NR!=1 || !ok}
' || fail 'this Mac does not match the requested maintainer box'
[ -n "${10}" ] && [ ! -e "${10}" ] && [ ! -L "${10}" ] || exit 2
parent=$(CDPATH='' cd "$(dirname "${10}")" && pwd -P) || exit 2
out=$parent/$(basename "${10}")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-test-capture.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
tag_commit() { git_read rev-parse --verify "refs/tags/$tag^{commit}"; }
release=$(tag_commit) || fail 'the exact release tag is unavailable'
clean_release() {
 [ "$(git_read rev-parse --verify HEAD)" = "$release" ] &&
 git_read status --porcelain --untracked-files=normal > "$w/status" && [ ! -s "$w/status" ]
}
clean_release || fail 'check out the complete unchanged release source'
plan_status=0
sh "$SELF/maintainer-test-plan.sh" --root "$root" --previous "$previous" --release "$release" --out "$w/plan" || plan_status=$?
[ "$plan_status" = 1 ] || fail 'the release range must have a complete plan requiring on-box tests'
awk -F '\t' -v prefix="$box:" '
 $1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="blocked" && index($4,prefix)==1 {
  print substr($4,length(prefix)+1);n++
 }
 END{exit !n}
' "$w/plan" > "$w/selected" || exit 2
identifier=$(sh "$root/scripts/product-name.sh" identifier shipyard) || exit 2
receipt() {
 # platform: guarded macOS-only call -- pkgutil reads the boot volume receipt without modifying it.
 /usr/sbin/pkgutil --pkg-info "$identifier" > "$1" &&
 awk -v identifier="$identifier" -v version="${tag#v}" -f "$SELF/maintainer-receipt.awk" "$1"
}
receipt "$w/receipt" || fail 'the exact version is not installed on the boot volume'
execution=0
sh "$root/scripts/maintainer-tests.sh" --require-passed "$box" > "$w/runner" 2>&1 || execution=$?
status=0
awk -v box="$box" -v execution="$execution" -f "$SELF/maintainer-results.awk" "$w/selected" "$w/runner" > "$w/results" || status=$?
case "$status" in
 0);;
 1)cat "$w/runner" >&2;;
 *)cat "$w/runner" >&2;fail 'the maintainer runner produced incomplete test evidence';;
esac
clean_release && [ "$(tag_commit)" = "$release" ] && receipt "$w/after" && cmp -s "$w/receipt" "$w/after" ||
 fail 'the tested release source or installed receipt changed'
hash() { shasum -a 256 < "$1" > "$w/hash" || return 2;read -r digest rest < "$w/hash" || return 2;printf '%s\n' "$digest"; }
plan_sha=$(hash "$w/plan");receipt_sha=$(hash "$w/receipt");runner_sha=$(hash "$w/runner")
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tmaintainer-test-result\nidentity\texecution-authority\tnone\n'
 printf 'identity\trelease-commit\t%s\nidentity\trelease-tag\t%s\nidentity\tbox\t%s\n' "$release" "$tag" "$box"
 printf 'identity\tos-version\t%s\nidentity\thardware-arch\t%s\n' "$os_version" "$hardware_arch"
 printf 'identity\tplan-sha256\t%s\nidentity\treceipt-sha256\t%s\nidentity\ttest-log-sha256\t%s\n' "$plan_sha" "$receipt_sha" "$runner_sha"
 cat "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR+10}' "$w/results")"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
