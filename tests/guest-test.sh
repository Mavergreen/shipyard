#!/bin/sh
# platform: host-agnostic -- the refusals run anywhere; the guest cases run only on Linux, with sudo,
#   chroot, mount and qemu stubbed, so no root and no binfmt entry are needed
#   usage: guest-test.sh
#          guest.sh refuses rows it has no guest for, hosts that cannot run one and binfmt entries it
#          cannot trust, picks its image from the pin, verifies it, and runs the script with the
#          workspace copied in and back, returning the script's status.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
G="$here/../scripts/guest.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: guest: $*"; exit 1; }
printf 'echo hi\n' > "$w/s.sh"
expect() {  # spec: $1 = label, $2 = exit status, $3 = phrase on stderr, the rest = guest.sh's arguments
  l=$1 want=$2 phrase=$3; shift 3
  rc=0; sh "$G" "$@" > "$w/out" 2> "$w/err" || rc=$?
  [ "$rc" = "$want" ] || fail "$l: exit $rc, wanted $want: $(cat "$w/err")"
  grep -qF -- "$phrase" "$w/err" || fail "$l: stderr lacks '$phrase': $(cat "$w/err")"
}
expect "no arguments" 64 usage:
expect "no os" 64 usage: run --arch riscv64 "$w/s.sh"
expect "no script" 64 "no script" run --os linux --arch riscv64 "$w/none.sh"
expect "linux-x86_64" 64 "ubuntu-24.04 (x86_64)" run --os linux --arch x86_64 "$w/s.sh"
expect "linux-arm64" 64 "ubuntu-24.04-arm" run --os linux --arch arm64 "$w/s.sh"
expect "a BSD" 64 "phase 2" run --os freebsd --arch amd64 "$w/s.sh"
expect "an unknown row" 64 "the rows are linux-riscv64" run --os plan9 --arch mips "$w/s.sh"
echo "ok: guest.sh refuses rows it has no guest for"
if [ "$(uname -s)" != Linux ]; then
  expect "a Mac" 69 "needs a Linux host" run --os linux --arch riscv64 "$w/s.sh"
  echo "ok: a Linux guest needs a Linux host (the rest runs on Linux)"
  exit 0
fi

mkdir -p "$w/bin" "$w/binfmt" "$w/cache" "$w/img/bin" "$w/img/etc" "$w/img/dev" "$w/ws" "$w/tmp"
printf '#!/bin/sh\nexec "$@"\n' > "$w/bin/fakesudo"
printf '#!/bin/sh\necho "mount $*" >> "%s/calls"\n' "$w" > "$w/bin/mount"
printf '#!/bin/sh\necho "umount $*" >> "%s/calls"\n' "$w" > "$w/bin/umount"
printf '#!/bin/sh\necho "qemu-riscv64 version ${QV:-8.2.2} (Debian 1:8.2.2+ds-0ubuntu1)"\n' > "$w/bin/qemu"
cat > "$w/bin/chroot" <<'SH'
#!/bin/sh
# spec: tests/guest-test.sh -- stands in for chroot R /bin/sh -c CMD by running CMD with / meaning R;
#       the environment is reset, so the log is found from R ($w/tmp/guest.X/root)
R=$1; shift
[ "$1" = /bin/sh ] && [ "$2" = -c ] || { echo "stub chroot: unexpected: $*" >&2; exit 99; }
cmd="$(printf '%s' "$3" | sed "s|/ws|$R/ws|g; s|/\.guest-script|$R/.guest-script|g")"
echo "chroot $R GUEST_OS=$GUEST_OS GUEST_ARCH=$GUEST_ARCH PATH=$PATH" >> "$(dirname "$(dirname "$(dirname "$R")")")/calls"
exec /bin/sh -c "$cmd"
SH
chmod +x "$w/bin/"*
entry() { printf '%s\ninterpreter %s\nflags: %s\noffset 0\n' "$1" "$w/bin/qemu" "$2" > "$w/binfmt/qemu-riscv64"; }
printf 'guest root\n' > "$w/img/etc/os-release"
(cd "$w/img" && tar -czf "$w/image.tar.gz" .)
if command -v sha256sum > /dev/null 2>&1; then sha="$(sha256sum < "$w/image.tar.gz" | cut -c1-64)"; else sha="$(shasum -a 256 < "$w/image.tar.gz" | cut -c1-64)"; fi
cp "$w/image.tar.gz" "$w/cache/$sha.tar.gz"
printf 'linux riscv64 24.04.4 %s https://example.invalid/old.tar.gz\nlinux riscv64 24.04.5 %s https://example.invalid/new.tar.gz\n' "$(printf '0%.0s' $(seq 64))" "$sha" > "$w/pin"
PATH="$w/bin:$PATH" SUDO="$w/bin/fakesudo" GUEST_BINFMT_DIR="$w/binfmt" GUEST_IMAGES_PIN="$w/pin" \
  MAVERGREEN_GUEST_CACHE="$w/cache" GUEST_CHROOT="$w/bin/chroot" TMPDIR="$w/tmp" CALLS="$w/calls"
export PATH SUDO GUEST_BINFMT_DIR GUEST_IMAGES_PIN MAVERGREEN_GUEST_CACHE GUEST_CHROOT TMPDIR CALLS

if [ "$(id -u)" -ne 0 ]; then
  SUDO= expect "no root and no sudo" 69 "needs root" run --os linux --arch riscv64 "$w/s.sh"
fi
expect "no binfmt entry" 69 "guest.sh setup --os linux --arch riscv64" run --os linux --arch riscv64 "$w/s.sh"
entry disabled POF; expect "a disabled entry" 69 "is disabled" run --os linux --arch riscv64 "$w/s.sh"
entry enabled PO; expect "no F flag" 69 "not F" run --os linux --arch riscv64 "$w/s.sh"
entry enabled POF; QV=7.2.0 expect "an old qemu" 69 "below the floor 8.2" run --os linux --arch riscv64 "$w/s.sh"
echo "ok: guest.sh refuses a host with no root, or no trustworthy binfmt entry"

printf 'in\n' > "$w/ws/in"
cat > "$w/s.sh" <<'SH'
cat in > out
echo "$GUEST_OS $GUEST_ARCH" >> out
cat /etc/os-release > /dev/null
exit 3
SH
: > "$w/calls"
expect "the guest runs" 3 "under qemu 8.2.2" run --os linux --arch riscv64 --workspace "$w/ws" "$w/s.sh"
grep -q "image linux riscv64 24.04.5 ($sha)" "$w/err" || fail "the last pin line wins: $(cat "$w/err")"
[ "$(cat "$w/ws/out")" = "in
linux riscv64" ] || fail "the workspace goes in and comes back: $(cat "$w/ws/out" 2>&1)"
grep -q "^mount --bind /dev .*/root/dev$" "$w/calls" && grep -q "^mount -t proc proc .*/root/proc$" "$w/calls" || fail "binds /dev and mounts /proc: $(cat "$w/calls")"
grep -q "^chroot .*/root GUEST_OS=linux GUEST_ARCH=riscv64 PATH=/usr/local/sbin:" "$w/calls" || fail "chroots with a clean environment: $(cat "$w/calls")"
[ -z "$(ls "$w/tmp")" ] || fail "leaves nothing in TMPDIR: $(ls "$w/tmp")"
echo "ok: the script runs with the workspace in and out, and its status is returned"

rm "$w/ws/out"
expect "an older --version" 1 "cannot fetch https://example.invalid/old.tar.gz" run --os linux --arch riscv64 --version 24.04.4 --workspace "$w/ws" "$w/s.sh"
expect "no such --version" 64 "no linux riscv64 24.04.9" run --os linux --arch riscv64 --version 24.04.9 --workspace "$w/ws" "$w/s.sh"
printf 'tampered' > "$w/cache/$sha.tar.gz"
expect "a tampered image" 1 "cannot fetch" run --os linux --arch riscv64 --workspace "$w/ws" "$w/s.sh"
[ ! -e "$w/ws/out" ] || fail "nothing runs from an unverified image"
echo "ok: the image comes from the pin, verified"
