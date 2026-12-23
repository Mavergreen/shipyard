#!/bin/sh
# platform: host-agnostic
#   usage: guest-pin-fill-test.sh
#          guest-pin-fill.sh writes the hash beside a version Renovate moved, read from the first mirror that
#          serves the release's CHECKSUM.SHA256, leaves every line whose version did not move as it was
#          (even when upstream's checksum for it changed), and refuses a branch with a commit by anyone
#          else, a checksum file that names the image other than once, and a release no mirror has.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
F="$here/../scripts/guest-pin-fill.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-pin-fill-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: guest-pin-fill: $*"; exit 1; }
A=1111111111111111111111111111111111111111111111111111111111111111
B=2222222222222222222222222222222222222222222222222222222222222222
N=3333333333333333333333333333333333333333333333333333333333333333
M=4444444444444444444444444444444444444444444444444444444444444444
sums() {  # spec: $1 = mirror root, $2 = version, $3 = amd64 hash, $4 = arm64 hash
  mkdir -p "$1/$2-RELEASE/amd64/Latest" "$1/$2-RELEASE/aarch64/Latest"
  printf 'SHA256 (FreeBSD-%s-RELEASE-amd64-BASIC-CLOUDINIT-ufs.qcow2.xz) = %s\nSHA256 (FreeBSD-%s-RELEASE-amd64-BASIC-CLOUDINIT-ufs.raw.xz) = %s\n' "$2" "$3" "$2" "$M" > "$1/$2-RELEASE/amd64/Latest/CHECKSUM.SHA256"
  printf 'SHA256 (FreeBSD-%s-RELEASE-arm64-aarch64-BASIC-CLOUDINIT-ufs.qcow2.xz) = %s\n' "$2" "$4" > "$1/$2-RELEASE/aarch64/Latest/CHECKSUM.SHA256"
}
sums "$w/live" 15.3 "$N" "$M"
sums "$w/archive" 15.2 "$M" "$M"
sums "$w/archive" 15.1 "$N" "$N"
export GUEST_FREEBSD_MIRRORS="file://$w/live file://$w/archive" SHIPYARD_FETCH_BACKOFF=0 SHIPYARD_FETCH_TRIES=1
r="$w/repo"
git init -q -b main "$r"
cd "$r"
mkdir scripts
printf 'linux riscv64 24.04.5 %s https://example/x.tar.gz\nfreebsd amd64 15.2 %s\nfreebsd arm64 15.2 %s\n' "$A" "$A" "$B" > scripts/guest-images.pin
git add -A && git -c user.name=maintainer -c user.email=m@example commit -qm base
git branch -q base
bump() {  # spec: $1 = author, $2 = sed expression applied to the pin
  sed "$2" scripts/guest-images.pin > "$w/p" && cp "$w/p" scripts/guest-images.pin
  git -c user.name="$1" -c user.email=b@example commit -qam bump
}
bump 'renovate[bot]' 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
out="$(sh "$F" --base base 2> "$w/err")" || fail "a Renovate bump: $(cat "$w/err")"
[ "$out" = "freebsd amd64 15.3 $N" ] || fail "a Renovate bump wrote '$out'"
grep -qx "freebsd amd64 15.3 $N" scripts/guest-images.pin || fail "the moved line lacks the new hash: $(cat scripts/guest-images.pin)"
grep -qx "freebsd arm64 15.2 $B" scripts/guest-images.pin || fail "a line whose version did not move was rewritten (upstream's 15.2 now says $M)"
grep -q "^linux riscv64 24.04.5 $A " scripts/guest-images.pin || fail "the linux line changed"
echo "ok: guest-pin-fill writes the hash beside a moved version, and only there"
git checkout -q -- scripts/guest-images.pin
git reset -q --hard base
bump 'renovate[bot]' 's/^freebsd arm64 15\.2 /freebsd arm64 15.1 /'
out="$(sh "$F" --base base 2> "$w/err")" || fail "an archived release: $(cat "$w/err")"
[ "$out" = "freebsd arm64 15.1 $N" ] || fail "an archived release wrote '$out'"
grep -qF "live/15.1-RELEASE/aarch64/Latest/CHECKSUM.SHA256" "$w/err" || fail "the live mirror's miss was not named: $(cat "$w/err")"
echo "ok: guest-pin-fill reads a release that left download.freebsd.org from the archive"
git reset -q --hard base
bump 'renovate[bot]' 's/^freebsd amd64 15\.2 /freebsd amd64 15.4 /'
rc=0; sh "$F" --base base > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "no mirror serves 15.4" "$w/err" || fail "a release no mirror has: exit $rc, $(cat "$w/err")"
grep -qx "freebsd amd64 15.4 $A" scripts/guest-images.pin || fail "a refusal changed the pin"
git reset -q --hard base
sums "$w/live" 15.5 "$N" "$N"
cat "$w/live/15.5-RELEASE/amd64/Latest/CHECKSUM.SHA256" "$w/live/15.5-RELEASE/amd64/Latest/CHECKSUM.SHA256" > "$w/twice"
cp "$w/twice" "$w/live/15.5-RELEASE/amd64/Latest/CHECKSUM.SHA256"
bump 'renovate[bot]' 's/^freebsd amd64 15\.2 /freebsd amd64 15.5 /'
rc=0; sh "$F" --base base > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "2 times, not once" "$w/err" || fail "an image named twice: exit $rc, $(cat "$w/err")"
echo "ok: guest-pin-fill refuses a release no mirror has, and a checksum file naming the image twice"
git reset -q --hard base
bump 'renovate[bot]' 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
bump 'someone' 's/x\.tar\.gz/y.tar.gz/'
rc=0; sh "$F" --base base > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "is by someone" "$w/err" || fail "a stranger's commit: exit $rc, $(cat "$w/err")"
grep -qx "freebsd amd64 15.3 $A" scripts/guest-images.pin || fail "a refused branch's pin was written"
echo "ok: guest-pin-fill refuses a branch with a commit by anyone but Renovate or the pins bot"
rc=0; sh "$F" > /dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || fail "no --base: exit $rc"
echo "ok: guest-pin-fill wants --base"
