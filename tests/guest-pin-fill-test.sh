#!/bin/sh
# platform: host-agnostic
#   usage: guest-pin-fill-test.sh
#          guest-pin-fill.sh writes the hash beside a version Renovate moved, read from the first mirror that
#          serves the release's CHECKSUM.SHA256, leaves every line whose version did not move as it was
#          (even when upstream's checksum for it changed), and refuses a branch with a commit GitHub does not
#          vouch for as a verified commit by Renovate or the pins bot (a forged author name, an unverified
#          one), a version that is not MAJOR.MINOR, a checksum file that names the image other than once,
#          and a release no mirror has. A netbsd line gets the SHA-256 of the image itself, fetched and
#          matched to the release's SHA512, from the archive when the cdn lacks it, and an image that
#          does not match is refused; an openbsd line's comes from SHA256.sig, checked with the key the
#          base's pinned OpenBSD carries (read once per release, through guest.sh), refusing a release whose
#          key it lacks, a malformed key and a signature that does not verify. Stubs stand for gh (GitHub's
#          commits API), guest.sh (GUEST_SH) and signify (SIGNIFY).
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
if command -v sha512sum > /dev/null 2>&1; then h512() { sha512sum < "$1" | cut -c1-128; }; else h512() { shasum -a 512 < "$1" | cut -c1-128; }; fi
if command -v sha256sum > /dev/null 2>&1; then h256() { sha256sum < "$1" | cut -c1-64; }; else h256() { shasum -a 256 < "$1" | cut -c1-64; }; fi
mkdir -p "$w/nbcdn" "$w/nbarchive/NetBSD-11.2/images"
printf 'netbsd image\n' > "$w/nbarchive/NetBSD-11.2/images/NetBSD-11.2-amd64-live.img.gz"
printf 'SHA512 (NetBSD-11.2-amd64-install.img.gz) = %s\nSHA512 (NetBSD-11.2-amd64-live.img.gz) = %s\n' "$A$A" \
  "$(h512 "$w/nbarchive/NetBSD-11.2/images/NetBSD-11.2-amd64-live.img.gz")" > "$w/nbarchive/NetBSD-11.2/images/SHA512"
export GUEST_NETBSD_MIRRORS="file://$w/nbcdn file://$w/nbarchive"
# platform: a stand-in signify: a key is a comment line and a key line, and SHA256.sig is a comment line,
#           "SIG <key line>", and the list; -V -e writes the list when the key lines match. A stand-in guest.sh
#           logs its arguments and runs the script with /etc/signify at $w/etc/VERSION
K1='RWSMSt0erHTctUxq2JDAgQRo64ztikp8JvQeiSPte3NZ0Geou0TkTEiE'
mkdir -p "$w/obcdn/8.1/amd64" "$w/obcdn/8.1/arm64" "$w/etc/8.0"
printf 'untrusted comment: openbsd 8.1 base public key\n%s\n' "$K1" > "$w/etc/8.0/openbsd-81-base.pub"
printf 'untrusted comment: verify with openbsd-81-base.pub\nSIG %s\nSHA256 (install81.iso) = %s\nSHA256 (install81.img) = %s\n' "$K1" "$M" "$N" > "$w/obcdn/8.1/amd64/SHA256.sig"
printf 'untrusted comment: verify with openbsd-81-base.pub\nSIG %s\nSHA256 (install81.iso) = %s\nSHA256 (install81.img) = %s\n' "$K1" "$N" "$B" > "$w/obcdn/8.1/arm64/SHA256.sig"
# platform: the stand-in signify takes -V -e -p KEY -x SIG -m OUT (and -q) and nothing else, as the real one
#           must be called to write the list it verified
cat > "$w/signify" <<'EOF'
#!/bin/sh
V= e= p= x= m=
while getopts Veqp:x:m: o; do
  case $o in (V) V=1 ;; (e) e=1 ;; (q) ;; (p) p=$OPTARG ;; (x) x=$OPTARG ;; (m) m=$OPTARG ;; (*) echo "signify: bad usage" >&2; exit 2 ;; esac
done
shift $((OPTIND - 1))
[ -n "$V" ] && [ -n "$e" ] && [ -n "$p" ] && [ -n "$x" ] && [ -n "$m" ] && [ $# -eq 0 ] || { echo "signify: not -V -e -p -x -m" >&2; exit 2; }
[ "$(sed -n 2p "$x")" = "SIG $(sed -n 2p "$p")" ] || { echo "signify: signature verification failed" >&2; exit 1; }
sed 1,2d "$x" > "$m"
EOF
cat > "$w/guest" <<EOF
#!/bin/sh
printf '%s\n' "GUEST_IMAGES_PIN=\$GUEST_IMAGES_PIN \$*" >> "$w/guest.log"
v= ws=; while [ \$# -gt 1 ]; do case "\$1" in (--version) v=\$2; shift ;; (--workspace) ws=\$2; shift ;; esac; shift; done
cd "\$ws" && sed "s#/etc/signify#$w/etc/\$v#" "\$1" > "$w/key-run.sh" && sh -e "$w/key-run.sh"
EOF
chmod +x "$w/signify" "$w/guest"
export GUEST_OPENBSD_MIRRORS="file://$w/obcdn" SIGNIFY="$w/signify" GUEST_SH="$w/guest"
# platform: the stub gh answers repos/R/commits/SHA as GitHub would, from the commit's author email:
#           $w/logins maps an email to the author and committer accounts and the verification GitHub would report
mkdir -p "$w/bin"
printf 'renovate@example renovate[bot] web-flow true\npins@example mavergreen-pins-bot[bot] web-flow true\nforger@example forger forger true\nunsigned@example renovate[bot] web-flow false\nsomeone@example someone someone true\nspoof@example renovate[bot] someone true\n' > "$w/logins"
cat > "$w/bin/gh" <<EOF
#!/bin/sh
[ "\$1" = api ] || exit 2
sha="\${2##*/}"
e="\$(git log -1 --format=%ae "\$sha" 2>/dev/null)" || { echo "HTTP 422: No commit found for SHA: \$sha" >&2; exit 1; }
awk -v e="\$e" '\$1 == e { print \$2, \$3, \$4; f = 1 } END { if (!f) print "- - false" }' "$w/logins"
EOF
chmod +x "$w/bin/gh"
PATH="$w/bin:$PATH"; export PATH
r="$w/repo"
git init -q -b main "$r"
cd "$r"
mkdir scripts
printf 'linux riscv64 24.04.5 %s https://example/x.tar.gz\nfreebsd amd64 15.2 %s\nfreebsd arm64 15.2 %s\nnetbsd amd64 11.1 %s\nopenbsd amd64 8.0 %s\nopenbsd arm64 8.0 %s\n' "$A" "$A" "$B" "$A" "$A" "$A" > scripts/guest-images.pin
git add -A && git -c user.name=maintainer -c user.email=m@example commit -qm base
git branch -q base
bump() {  # spec: $1 = author name, $2 = author email (which the stub gh maps to an account), $3 = sed expression applied to the pin
  sed "$3" scripts/guest-images.pin > "$w/p" && cp "$w/p" scripts/guest-images.pin
  git -c user.name="$1" -c user.email="$2" commit -qam bump
}
bump 'renovate[bot]' renovate@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
out="$(sh "$F" --base base --repo Mavergreen/shipyard 2> "$w/err")" || fail "a Renovate bump: $(cat "$w/err")"
[ "$out" = "freebsd amd64 15.3 $N" ] || fail "a Renovate bump wrote '$out'"
grep -qx "freebsd amd64 15.3 $N" scripts/guest-images.pin || fail "the moved line lacks the new hash: $(cat scripts/guest-images.pin)"
grep -qx "freebsd arm64 15.2 $B" scripts/guest-images.pin || fail "a line whose version did not move was rewritten (upstream's 15.2 now says $M)"
grep -q "^linux riscv64 24.04.5 $A " scripts/guest-images.pin || fail "the linux line changed"
echo "ok: guest-pin-fill writes the hash beside a moved version, and only there"
git checkout -q -- scripts/guest-images.pin
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^freebsd arm64 15\.2 /freebsd arm64 15.1 /'
out="$(sh "$F" --base base --repo Mavergreen/shipyard 2> "$w/err")" || fail "an archived release: $(cat "$w/err")"
[ "$out" = "freebsd arm64 15.1 $N" ] || fail "an archived release wrote '$out'"
grep -qF "live/15.1-RELEASE/aarch64/Latest/CHECKSUM.SHA256" "$w/err" || fail "the live mirror's miss was not named: $(cat "$w/err")"
echo "ok: guest-pin-fill reads a release that left download.freebsd.org from the archive"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^netbsd amd64 11\.1 /netbsd amd64 11.2 /'
out="$(sh "$F" --base base --repo Mavergreen/shipyard 2> "$w/err")" || fail "a netbsd bump: $(cat "$w/err")"
nb="$(h256 "$w/nbarchive/NetBSD-11.2/images/NetBSD-11.2-amd64-live.img.gz")"
[ "$out" = "netbsd amd64 11.2 $nb" ] || fail "a netbsd bump wrote '$out'"
grep -qx "netbsd amd64 11.2 $nb" scripts/guest-images.pin || fail "the netbsd line lacks the image's hash: $(cat scripts/guest-images.pin)"
grep -qF "nbcdn/NetBSD-11.2/images/SHA512" "$w/err" || fail "the cdn's miss was not named: $(cat "$w/err")"
git reset -q --hard base
printf 'swapped\n' > "$w/nbarchive/NetBSD-11.2/images/NetBSD-11.2-amd64-live.img.gz"
bump 'renovate[bot]' renovate@example 's/^netbsd amd64 11\.1 /netbsd amd64 11.2 /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "does not match" "$w/err" || fail "a netbsd image that does not match its SHA512: exit $rc, $(cat "$w/err")"
grep -qx "netbsd amd64 11.2 $A" scripts/guest-images.pin || fail "a refused netbsd image was pinned"
echo "ok: guest-pin-fill pins a netbsd image's own SHA-256 once it matches the release's SHA512, and refuses one that does not"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^openbsd amd64 8\.0 /openbsd amd64 8.1 /;s/^openbsd arm64 8\.0 /openbsd arm64 8.1 /'
rm -f "$w/guest.log"
out="$(sh "$F" --base base --repo Mavergreen/shipyard 2> "$w/err")" || fail "an openbsd bump: $(cat "$w/err")"
[ "$out" = "openbsd amd64 8.1 $N
openbsd arm64 8.1 $B" ] || fail "an openbsd bump wrote '$out' (each arch's own SHA256.sig)"
[ "$(wc -l < "$w/guest.log" | tr -d ' ')" = 1 ] && grep -q "^GUEST_IMAGES_PIN=.* run --os openbsd --arch amd64 --version 8.0 " "$w/guest.log" \
  || fail "the key was not read once from the base's pinned openbsd amd64: $(cat "$w/guest.log")"
echo "ok: guest-pin-fill reads an openbsd hash from SHA256.sig, verified with the key the base's OpenBSD carries, booted once"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^openbsd amd64 8\.0 /openbsd amd64 8.2 /'
mkdir -p "$w/obcdn/8.2/amd64"; cp "$w/obcdn/8.1/amd64/SHA256.sig" "$w/obcdn/8.2/amd64/SHA256.sig"
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "carries no /etc/signify/openbsd-82-base.pub" "$w/err" || fail "a release two ahead: exit $rc, $(cat "$w/err")"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^openbsd amd64 8\.0 /openbsd amd64 8.1 /'
printf 'SHA256 (install81.img) = %s\n' "$M" >> "$w/obcdn/8.1/amd64/SHA256.sig"
sed -i.bak 's/^SIG .*/SIG RWSsomeoneelsesKeyxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx/' "$w/obcdn/8.1/amd64/SHA256.sig"
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "does not verify with openbsd-81-base.pub" "$w/err" || fail "a SHA256.sig signed by another key: exit $rc, $(cat "$w/err")"
grep -qx "openbsd amd64 8.1 $A" scripts/guest-images.pin || fail "an unverified openbsd hash was written"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^openbsd amd64 8\.0 /openbsd amd64 8.1 /'
printf 'untrusted comment: x\n%s\nextra\n' "$K1" > "$w/etc/8.0/openbsd-81-base.pub"
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "not a comment line and a key line" "$w/err" || fail "a malformed key: exit $rc, $(cat "$w/err")"
echo "ok: guest-pin-fill refuses an openbsd release two ahead, a signature by another key, and a malformed key"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.4 /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "no mirror serves 15.4" "$w/err" || fail "a release no mirror has: exit $rc, $(cat "$w/err")"
grep -qx "freebsd amd64 15.4 $A" scripts/guest-images.pin || fail "a refusal changed the pin"
git reset -q --hard base
sums "$w/live" 15.5 "$N" "$N"
cat "$w/live/15.5-RELEASE/amd64/Latest/CHECKSUM.SHA256" "$w/live/15.5-RELEASE/amd64/Latest/CHECKSUM.SHA256" > "$w/twice"
cp "$w/twice" "$w/live/15.5-RELEASE/amd64/Latest/CHECKSUM.SHA256"
bump 'renovate[bot]' renovate@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.5 /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "2 times, not once" "$w/err" || fail "an image named twice: exit $rc, $(cat "$w/err")"
echo "ok: guest-pin-fill refuses a release no mirror has, and a checksum file naming the image twice"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
bump 'someone' someone@example 's/x\.tar\.gz/y.tar.gz/'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "authored by someone" "$w/err" || fail "a stranger's commit: exit $rc, $(cat "$w/err")"
grep -qx "freebsd amd64 15.3 $A" scripts/guest-images.pin || fail "a refused branch's pin was written"
git reset -q --hard base
bump 'renovate[bot]' forger@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "authored by forger" "$w/err" || fail "a forged author name: exit $rc, $(cat "$w/err")"
git reset -q --hard base
bump 'renovate[bot]' unsigned@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "verified false" "$w/err" || fail "an unverified commit: exit $rc, $(cat "$w/err")"
git reset -q --hard base
bump 'renovate[bot]' spoof@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "committed by someone" "$w/err" || fail "a commit whose author email is Renovate's, committed by someone else: exit $rc, $(cat "$w/err")"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3 /'
bump 'mavergreen-pins-bot[bot]' pins@example 's/^freebsd arm64 15\.2 /freebsd arm64 15.1 /'
out="$(sh "$F" --base base --repo Mavergreen/shipyard 2> "$w/err")" || fail "Renovate's and the pins bot's commits: $(cat "$w/err")"
[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 2 ] || fail "Renovate's and the pins bot's commits wrote '$out'"
echo "ok: guest-pin-fill takes only GitHub's word that a commit is a verified one by Renovate or the pins bot"
git reset -q --hard base
bump 'renovate[bot]' renovate@example 's/^freebsd amd64 15\.2 /freebsd amd64 15.3;x /'
rc=0; sh "$F" --base base --repo Mavergreen/shipyard > /dev/null 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && grep -qF "a version is MAJOR.MINOR" "$w/err" || fail "a malformed version: exit $rc, $(cat "$w/err")"
echo "ok: guest-pin-fill refuses a version that is not MAJOR.MINOR"
rc=0; sh "$F" --repo Mavergreen/shipyard > /dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || fail "no --base: exit $rc"
rc=0; sh "$F" --base base > /dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || fail "no --repo: exit $rc"
echo "ok: guest-pin-fill wants --base and --repo"
