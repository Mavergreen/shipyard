#!/bin/sh
# platform: host-agnostic -- run needs a Linux or macOS host (69 on any other): rehearsed under Linux's
#   qemu-system (KVM on pet and GHA ubuntu-24.04) and a Mac's (pkgsrc qemu, hvf for a guest of the host's arch,
#   QUEUE 365); setup is Linux's alone, since it installs qemu with apt-get
#   usage: guest-vm.sh setup|fetch|run OS ARCH VERSION PACKAGES WORKSPACE [SCRIPT]
#          guest.sh's virtual-machine rows, freebsd, netbsd and openbsd, amd64 and arm64; call
#          guest.sh, not this. openbsd installs per run from OpenBSD's own install image (installVV.img,
#          from cdn.openbsd.org, pinned whole by SHA-256), through OVMF (arm64: the aarch64 firmware): a first boot autoinstalls onto a
#          fresh disk, answered by guest-console.py openbsd-install, and a second boots the disk
#          single-user, where guest-console.py writes the run's keys before multi-user; packages come
#          from pkg_add, and /ws comes back through pax, which refuses a name with a newline.
#          netbsd boots NetBSD's own live image (amd64) or arm64.img (an installed system either way), fetched from cdn.netbsd.org, then
#          archive.netbsd.org, and verified against its pinned SHA-256 alone: NetBSD signs no checksum file,
#          so the pin is the trust anchor. amd64 boots through the host's OVMF (else pkgsrc's edk2-x86_64-code.fd
#          with edk2-i386-vars.fd; GUEST_OVMF names the code file, and its VARS twin is copied), arm64 through the firmware below, and with no seed: guest-console.py answers amd64's boot menu on the
#          serial console (arm64's firmware console is serial already) and, as root, which the image lets log in there with no password, writes the
#          run's key and host key; pkg_add uses cdn.netbsd.org unless GUEST_NETBSD_PKGSRC_HOST selects ftp.jaist.ac.jp.
#          The freebsd image is
#          FreeBSD's own BASIC-CLOUDINIT UFS qcow2.xz, fetched from upstream (guest_freebsd_pinned_mirrors:
#          download.freebsd.org, then archive.freebsd.org and its mirror) and verified against
#          the SHA-256 its guest-images.pin line pins, never against a checksum file read now; nothing is
#          mirrored or redistributed. run boots a throwaway copy of it under qemu-system (KVM when the host
#          is that arch and /dev/kvm is read-write for you, else HVF when the host is that arch and qemu's
#          -accel help lists it, else TCG, said on stderr (guest_accel); the workspace is packed without
#          a bsdtar's extended attributes and Mac metadata, which the guest's tar cannot restore; arm64 boots through
#          the host's qemu-efi-aarch64 firmware, else pkgsrc's edk2-aarch64-code.fd; GUEST_EFI overrides), configured by a NoCloud seed that
#          carries a key pair made for this run alone and the guest's host key, so ssh to it is pinned;
#          copies the workspace (DIR, else the current directory; never /) in at /ws, installs PKGs with
#          pkg, runs SCRIPT (POSIX sh -e) there as the guest's root with GUEST_OS and GUEST_ARCH set, and
#          copies /ws back over DIR: what the script made or changed arrives, owned by you; what it
#          deleted is not deleted in DIR. Only regular files and directories come back, each under a plain
#          relative name once: a link, a device, a fifo, an absolute or ../ name, a name twice, a path
#          through a symlink in DIR, or a file the guest made a directory (or the reverse) refuses the copy
#          back whole, before anything is written. A file arrives by rename(2) onto its entry, never written
#          through one, with its mode masked to 0755 and no owner. The copy-back needs a python3 with the
#          CVE-2025-4517 tarfile fixes (69 without). The guest is a real VM, not the host's root, and needs
#          no root: run
#          refuses it (69), and only setup takes it, to install qemu with apt-get. The exit status is the
#          script's (255 when ssh itself fails). The VM is killed, and its copy and any half fetch
#          removed, on every exit; once guest.sh is gone however it went (SIGKILL to it or its group
#          included) a watcher kills the VM and a reaper, both in sessions of their own and started before
#          the fetch, removes the rest. fetch has no reaper (it runs on a Mac too): a fetch killed
#          outright leaves a stage directory the next fetch sweeps. GUEST_DISK_GROW (default 10G) is added to
#          the image's disk, which the guest grows into; GUEST_BOOT_TIMEOUT (default 900s) bounds the wait
#          for ssh; GUEST_MEMORY (default 4096, MB) and GUEST_CPUS (default 4; 1 for netbsd under TCG) size the VM.
#          Exit 64 on a row or line this has no image for, 69 when the host cannot run it (naming what it
#          needs), 1 when the image cannot be fetched verified or the VM does not come up.
# spec: tests/guest-vm-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
PIN="${GUEST_IMAGES_PIN:-$SELF/guest-images.pin}"
die() { echo "guest: $*" >&2; exit "${2:-1}"; }
[ $# -ge 6 ] || die "guest-vm.sh is guest.sh's: call guest.sh" 64
cmd=$1 os=$2 arch=$3 version=$4 packages=$5 ws=$6; shift 6
script=${1:-}
. "$SELF/guest-lib.sh"
. "$SELF/lib/sudo-opt-in.sh"
case "$arch" in
  (amd64) qemu=qemu-system-x86_64 hostarch=x86_64 apt_qemu=qemu-system-x86 ;;
  (arm64) qemu=qemu-system-aarch64 hostarch=aarch64 apt_qemu="qemu-system-arm qemu-efi-aarch64" ;;
  (*) die "no $os-$arch virtual machine" 64 ;;
esac
on_linux() { [ "$(uname -s)" = Linux ] || die "setup installs qemu with apt-get, on Linux alone: on $(uname -s), install qemu yourself (pkgsrc's or Homebrew's)" 69; }
vm_host() {
  case "$(uname -s)" in (Linux|Darwin) ;; (*) die "a $os guest runs only on a Linux or macOS host's qemu-system, not on $(uname -s)" 69 ;; esac
}

if [ "$cmd" = setup ]; then
  on_linux
  command -v apt-get > /dev/null 2>&1 || die "setup installs qemu with apt-get, which this host lacks" 69
  # spec: scripts/guest.sh "A Linux guest needs root" -- sudo -n only under CI or when asked, as there
  if [ "$(id -u)" -eq 0 ]; then S=""
  elif ! shipyard_sudo_asked; then
    die "setup installs qemu with apt-get as root, and outside CI runs sudo only when asked: run as root, or set MAVERGREEN_ALLOW_SUDO=1 to let it use sudo -n" 69
  elif shipyard_sudo_n; then S="sudo -n"
  else die "setup needs root, or sudo -n, to install qemu with apt-get" 69; fi
  p="$apt_qemu qemu-utils xz-utils openssh-client genisoimage"
  [ "$arch" != amd64 ] || [ "$os" = freebsd ] || p="$p ovmf"
  $S env DEBIAN_FRONTEND=noninteractive apt-get update -qq > /dev/null || die "apt-get update failed"
  # spec: tests/guest-vm-test.sh -- word splitting of the package list is the point
  $S env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $p > /dev/null || die "apt-get install $p failed"
  echo "guest: installed $p" >&2
  exit 0
fi

line="$(guest_pin_row "$PIN" "$os" "$arch" "$version")"
[ -n "$line" ] || die "guest-images.pin has no $os $arch ${version:-image}" 64
set -f; set -- $line; set +f
[ $# -eq 4 ] || die "guest-images.pin's $os $arch line has $# fields, not OS ARCH VERSION SHA256" 64
version=$3 sha=$4
case "$os" in
  (freebsd) path="$(guest_freebsd_path "$version" "$arch")" || die "no $os $arch image path" 64
            mirrors="$(guest_freebsd_pinned_mirrors)" ext=qcow2.xz unpack=xz fmt=qcow2 ;;
  (netbsd) path="$(guest_netbsd_path "$version" "$arch")" || die "no $os $arch image path" 64
           mirrors="$(guest_netbsd_pinned_mirrors)" ext=img.gz unpack=gzip fmt=raw ;;
  (openbsd) path="$(guest_openbsd_path "$version" "$arch")" || die "no $os $arch image path" 64
            mirrors="$(guest_openbsd_mirrors)" ext=img unpack= fmt=qcow2 ;;
  (*) die "no $os virtual machine" 64 ;;
esac
set -f; set --
for m in $mirrors; do set -- "$@" "${m%/}/$path"; done
set +f
[ "$cmd" = fetch ] || {
  vm_host
  command -v "$qemu" > /dev/null 2>&1 || die "no $qemu: run guest.sh setup --os $os --arch $arch, or install it" 69
  for c in qemu-img $unpack ssh ssh-keygen tar python3; do
    command -v "$c" > /dev/null 2>&1 || die "no $c: run guest.sh setup --os $os --arch $arch, or install it" 69
  done
  iso=
  if [ "$os" = freebsd ]; then
    for c in genisoimage mkisofs xorriso; do command -v "$c" > /dev/null 2>&1 && { iso=$c; break; }; done
    [ -n "$iso" ] || die "no genisoimage, mkisofs or xorriso to make the NoCloud seed: run guest.sh setup" 69
  fi
  # spec: https://www.cve.org/CVERecord?id=CVE-2025-4517 -- the copy-back reads the guest's archive with
  #       tarfile, so its python3 must carry the 2025-06 tarfile fixes: upstream 3.9.23, 3.10.18, 3.11.13,
  #       3.12.11, 3.13.4 or 3.14, or a distro build whose changelog names CVE-2025-4517 (Ubuntu's 3.12.3)
  pyok="$(python3 -I - <<'PY' 2>&1
import gzip, os, subprocess, sys, tarfile
fixed = {(3, 9): 23, (3, 10): 18, (3, 11): 13, (3, 12): 11, (3, 13): 4}
v = sys.version_info
if v[:2] >= (3, 14) or v[2] >= fixed.get(v[:2], 1 << 30):
    print("ok %d.%d.%d" % v[:3]); sys.exit(0)
try:
    pkg = subprocess.run(["dpkg-query", "-S", os.path.realpath(tarfile.__file__)], capture_output=True, text=True).stdout.split(":")[0]
    log = "/usr/share/doc/%s/changelog.Debian.gz" % pkg
    if pkg and "CVE-2025-4517" in gzip.open(log, "rt", errors="replace").read():
        print("ok %d.%d.%d (%s names CVE-2025-4517)" % (v[:3] + (log,))); sys.exit(0)
except (OSError, IndexError):
    pass
print("python3 %d.%d.%d lacks the CVE-2025-4517 tarfile fixes" % v[:3])
sys.exit(1)
PY
)" || die "$pyok: the copy-back needs a python3 that has them" 69
  echo "guest: python3 ${pyok#ok }" >&2
}
. "$SELF/mavericks_fetch.sh"
cache="${MAVERGREEN_GUEST_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen-guest}"
image="$cache/$sha.$ext"
T= stage= vpid= cpid= reaper=
cleanup() {
  # spec: tests/guest-vm-test.sh -- ignore signals first: a second one mid-cleanup would leave the VM's copy
  trap '' HUP INT TERM
  if [ -n "$vpid" ]; then kill -TERM "$vpid" 2>/dev/null || :; wait "$vpid" 2>/dev/null || :; fi
  if [ -n "$cpid" ]; then kill -TERM "$cpid" 2>/dev/null || :; wait "$cpid" 2>/dev/null || :; fi
  [ -z "$T" ] || rm -rf "$T"
  [ -z "$stage" ] || rm -rf "$stage"
  [ -z "${wstage:-}" ] || rm -rf "$wstage"
  if [ -n "$reaper" ]; then kill -TERM "$reaper" 2>/dev/null || :; wait "$reaper" 2>/dev/null || :; fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
# spec: tests/guest-vm-test.sh -- sh runs a trap only once its foreground command ends, so what may take
#       minutes runs in the background and is waited for, which a signal interrupts; fd 3 carries the
#       caller's stdin past dash, which gives an asynchronous command /dev/null before its own redirections
bg() { { "$@" <&3 3<&- & _bg=$!; } 3<&0; wait "$_bg"; }

if [ "$cmd" = run ]; then
  [ "$(id -u)" -ne 0 ] || die "a $os run refuses root: it needs none, and root would extract the guest's /ws with the owners and modes the guest chose" 69
  case "$packages" in (*[!A-Za-z0-9._+@/\ -]*) die "a package name may hold only letters, digits and ._+@/-: $packages" 64 ;; esac
  ws="${ws:-$PWD}"
  [ -d "$ws" ] || die "no workspace $ws" 64
  ws="$(cd "$ws" && pwd -P)"
  [ "$ws" != / ] || die "the workspace may not be /: it is copied back over" 64
  accel="$(guest_accel "$hostarch" "$qemu")"
  if [ "$accel" = tcg ]; then
    echo "guest: $os $arch under TCG, not KVM or HVF: slower (either needs a $hostarch host: KVM with /dev/kvm read-write for you, HVF in qemu's -accel help)" >&2
  else echo "guest: $os $arch under $accel" >&2; fi
  efi=
  if [ "$arch" = arm64 ]; then
    efi="$(guest_firmware "${GUEST_EFI:-} $guest_efi_aarch64")" || efi=
    [ -n "$efi" ] || die "no aarch64 UEFI firmware (qemu-efi-aarch64): run guest.sh setup --os $os --arch $arch, or set GUEST_EFI" 69
  elif [ "$os" != freebsd ]; then
    # spec: https://man.netbsd.org/boot.cfg.5 -- under OVMF efiboot's menu reads the serial console, which
    #       the BIOS loader's does not (OpenBSD's BOOTX64 is answered there too); ovmf ships this pair on
    #       ubuntu-24.04 (2024.02) and 26.04 (2025.11)
    efi="$(guest_firmware "${GUEST_OVMF:-} $guest_ovmf_x86_64" vars)" || efi=
    [ -n "$efi" ] || die "no OVMF firmware with its VARS file (ovmf): run guest.sh setup --os $os --arch $arch, or set GUEST_OVMF" 69
  fi
  _tmp="${TMPDIR:-/tmp}"
  T="$(mktemp -d "${_tmp%/}/guest.XXXXXX")" || die "cannot make a temporary directory"
fi
mkdir -p "$cache" || die "cannot make the cache $cache"
# spec: tests/guest-vm-test.sh -- a fetch stages in a directory named for its pid, so a fetch killed outright
#       (where no reaper runs: fetch on a Mac) leaves one a later fetch sweeps once that pid is gone
for d in "$cache"/.stage.*; do
  [ -d "$d" ] || continue
  dp="${d#"$cache"/.stage.}"; dp="${dp%%.*}"
  kill -0 "$dp" 2>/dev/null || rm -rf "$d"
done
stage="$(mktemp -d "$cache/.stage.$$.XXXXXX")" || die "cannot stage in $cache"
if [ "$cmd" = run ]; then
  # spec: tests/guest-vm-test.sh -- the reaper starts before anything large is written, in a session of its
  #       own, so SIGKILL to guest.sh or its group, at any step, leaves neither the VM's copy nor a half fetch
  wstage="$ws/.guest-stage.$$"
  [ ! -e "$wstage" ] || die "$wstage is in the way of the copy-back's stage"
  GUEST_WATCH_RM="$T
$stage
$wstage" python3 -I "$SELF/lib/setsid.py" sh -c "$guest_watch" guest-reap "$$" sleep 2147483647 &
  reaper=$!
fi
if ! { [ -f "$image" ] && shipyard_fetch_verified "$1" "$sha" "$cache" "$sha.$ext"; }; then
  bg shipyard_fetch_verified_any "$sha" "$stage/$sha.$ext" "$@" || die "cannot fetch $os $arch $version verified from any of: $*"
  mv -f "$stage/$sha.$ext" "$image" || die "cannot move the image into $cache"
fi
rm -rf "$stage"; stage=
echo "guest: image $os $arch $version ($sha)" >&2
if [ "$cmd" = fetch ]; then printf '%s\n' "$image"; exit 0; fi

if [ -n "$unpack" ]; then bg "$unpack" -dc "$image" > "$T/disk.$fmt" || die "cannot unpack $image"
else qemu-img create -q -f "$fmt" "$T/disk.$fmt" 6G || die "cannot make the guest's disk"; fi
qemu-img resize -q -f "$fmt" "$T/disk.$fmt" "+${GUEST_DISK_GROW:-10G}" || die "cannot grow the guest's disk by ${GUEST_DISK_GROW:-10G}"
ssh-keygen -q -t ed25519 -N '' -C guest-client -f "$T/key" || die "cannot make the run's key"
ssh-keygen -q -t ed25519 -N '' -C guest-host -f "$T/host" || die "cannot make the guest's host key"
if [ "$os" = freebsd ]; then
mkdir "$T/seed"
printf 'instance-id: guest-%s\nlocal-hostname: guest\n' "$$" > "$T/seed/meta-data"
# spec: FreeBSD libexec/nuageinit/nuageinit -- users: an existing user (root) only gains the key; ssh_keys
#       writes /etc/ssh/ssh_host_ed25519_key{,.pub}; write_files append adds the line before sshd starts
{
  printf '#cloud-config\nusers:\n  - name: root\n    ssh_authorized_keys:\n      - %s\n' "$(cat "$T/key.pub")"
  printf 'ssh_keys:\n  ed25519_private: |\n'
  sed 's/^/    /' "$T/host"
  printf '  ed25519_public: %s\n' "$(cat "$T/host.pub")"
  printf 'write_files:\n  - path: /etc/ssh/sshd_config\n    append: true\n    content: |\n      PermitRootLogin prohibit-password\n'
} > "$T/seed/user-data"
case "$iso" in
  (xorriso) xorriso -as mkisofs -quiet -output "$T/seed.iso" -volid cidata -joliet -rock "$T/seed/user-data" "$T/seed/meta-data" ;;
  (*) "$iso" -quiet -output "$T/seed.iso" -volid cidata -joliet -rock "$T/seed/user-data" "$T/seed/meta-data" ;;
esac || die "cannot make the NoCloud seed with $iso"
rm -f "$T/host"
fi
# shellcheck disable=SC2046
bg tar $(guest_tar_flags) -C "$ws" -cf "$T/in.tar" . || die "cannot pack the workspace $ws"

if [ "$arch" = amd64 ]; then
  if [ "$accel" != tcg ]; then set -- -machine q35 -accel "$accel" -cpu host; else set -- -machine q35 -accel tcg,thread=multi -cpu max; fi
  if [ "$os" != freebsd ]; then
    cp "$efi" "$T/efi.fd" && cp "$(guest_ovmf_vars "$efi")" "$T/vars.fd" || die "cannot stage the UEFI firmware $efi"
    set -- "$@" -drive "if=pflash,format=raw,readonly=on,file=$T/efi.fd" -drive "if=pflash,format=raw,file=$T/vars.fd"
  fi
else
  # platform: 10.9 has no truncate(1); dd with an empty input sets the size and keeps what is there (10.9 and Linux, 2026-12-26)
  cp "$efi" "$T/efi.fd" && dd if=/dev/null of="$T/efi.fd" bs=1048576 seek=64 2> /dev/null && dd if=/dev/null of="$T/vars.fd" bs=1048576 seek=64 2> /dev/null || die "cannot stage the UEFI firmware $efi"
  # platform: qemu 10.2.1 with edk2 2025.11 (ubuntu-26.04) hangs the firmware after its banner under -cpu max,
  #           with or without pauth-impdef; neoverse-n1 boots there and under 24.04's qemu 8.2 (2026-12-23)
  if [ "$accel" != tcg ]; then set -- -machine virt -accel "$accel" -cpu host; else set -- -machine virt -accel tcg,thread=multi -cpu neoverse-n1; fi
  set -- "$@" -drive "if=pflash,format=raw,readonly=on,file=$T/efi.fd" -drive "if=pflash,format=raw,file=$T/vars.fd"
fi
# platform: NetBSD's kernel panics when one CPU sees another stand still for 15s ("cpu1: heart stopped beating"),
#           which an emulated CPU does on a busy host (GHA run 51882717583, 17s into arm64's boot). One CPU has no
#           other to watch, and under TCG boots sooner: 195s against 297s with four (10.9, 2026-12-26)
cpus=4; [ "$os-$accel" != netbsd-tcg ] || cpus=1
set -- "$@" -smp "${GUEST_CPUS:-$cpus}" -m "${GUEST_MEMORY:-4096}" -display none
native=; [ "$arch" = amd64 ] || native=serial-native
started="$(date +%s)" limit="${GUEST_BOOT_TIMEOUT:-900}"
# spec: https://man.openbsd.org/autoinstall.8 -- OpenBSD's install answered over the console takes 76s to
#       126s under KVM, 1005s under TCG (pet, 2026-12-23), so its budget, both boots, is 3600s; arm64's
#       whole run on GHA ubuntu-24.04 is measured by ci.yml's guest-openbsd job
[ "$os" != openbsd ] || limit="${GUEST_BOOT_TIMEOUT:-3600}"
if [ "$os" = openbsd ]; then
  # platform: OpenBSD's installer names disks by PCI order, so the target is pinned before the media:
  #           sd0 and sd1, as its answers say (arm64's virt board enumerated them the other way, 2026-12-23)
  rm -f "$T/console"
  python3 -I "$SELF/lib/setsid.py" sh -c "$guest_watch" guest-watch "$$" "$qemu" "$@" -no-reboot -serial "unix:$T/console,server=on,wait=off" \
    -drive "if=none,id=target,format=$fmt,file=$T/disk.$fmt" -device virtio-blk-pci,drive=target,addr=0x4 \
    -drive "if=none,id=media,format=raw,readonly=on,file=$image" -device virtio-blk-pci,drive=media,addr=0x5 \
    -netdev user,id=n0 -device virtio-net-pci,netdev=n0,romfile= > /dev/null 2> "$T/qemu.err" &
  vpid=$!
  python3 -I "$SELF/guest-console.py" openbsd-install "$T/console" "$T/serial.log" "$T/key.pub" $native > /dev/null 2> "$T/console.err" &
  cpid=$!
  while kill -0 "$vpid" 2>/dev/null; do
    if [ -n "$cpid" ] && ! kill -0 "$cpid" 2>/dev/null; then
      crc=0; wait "$cpid" 2>/dev/null || crc=$?; cpid=
      [ "$crc" -eq 0 ] || die "the installer did not take its answers: $(cat "$T/console.err")"
    fi
    [ $(( $(date +%s) - started )) -lt "$limit" ] || die "the install did not finish in ${limit}s: $(tail -20 "$T/serial.log" 2>/dev/null)"
    sleep 3
  done
  wait "$vpid" 2>/dev/null || :; vpid=
  if [ -n "$cpid" ]; then crc=0; wait "$cpid" 2>/dev/null || crc=$?; cpid=
    [ "$crc" -eq 0 ] || die "the installer did not take its answers: $(cat "$T/console.err")"; fi
  echo "guest: $os $arch $version installed in $(( $(date +%s) - started ))s" >&2
fi
set -- "$@" -drive "if=virtio,format=$fmt,file=$T/disk.$fmt"
if [ "$os" = freebsd ]; then set -- "$@" -serial "file:$T/serial.log" -drive "if=virtio,format=raw,file=$T/seed.iso"
else set -- "$@" -serial "unix:$T/console,server=on,wait=off"; fi
# spec: tests/guest-vm-test.sh -- a port another process holds makes qemu exit at once, naming hostfwd;
#       the next of five is tried, and the pinned host key keeps a process that holds it from posing as the guest;
#       setsid puts the watcher and qemu in a session of their own, so a KILL to guest.sh's process group
#       leaves the watcher to kill qemu (and the reaper to remove the VM's copy); romfile= boots the NIC with no option ROM,
#       which noble's qemu-system-arm lacks (efi-virtio.rom, GHA ubuntu-24.04, 2026-12-23) and UEFI does not need
try=0 up=
while [ -z "$up" ]; do
  try=$((try + 1))
  [ "$try" -le 5 ] || die "no free port for the guest's ssh after five tries: $(tail -3 "$T/qemu.err")"
  port=$(( 20000 + ($$ * 7 + try * 1013) % 40000 ))
  printf '[127.0.0.1]:%s %s\n' "$port" "$(cut -d' ' -f1,2 "$T/host.pub")" > "$T/known_hosts"
  rm -f "$T/console"
  python3 -I "$SELF/lib/setsid.py" sh -c "$guest_watch" guest-watch "$$" "$qemu" "$@" \
    -netdev "user,id=n0,hostfwd=tcp:127.0.0.1:$port-:22" -device virtio-net-pci,netdev=n0,romfile= > /dev/null 2> "$T/qemu.err" &
  vpid=$!
  if [ "$os" != freebsd ]; then
    # spec: scripts/guest-console.py -- it writes the run's keys over the console, then copies the console
    #       to serial.log until qemu closes it, so it ends with qemu; ssh pinned to the host key it wrote
    #       is the proof every line arrived
    python3 -I "$SELF/guest-console.py" "$os" "$T/console" "$T/serial.log" "$T/key.pub" "$T/host" $native > /dev/null 2> "$T/console.err" &
    cpid=$!
  fi
  while :; do
    if ssh -F /dev/null -i "$T/key" -p "$port" -o UserKnownHostsFile="$T/known_hosts" -o StrictHostKeyChecking=yes \
         -o BatchMode=yes -o ConnectTimeout=5 -o LogLevel=ERROR root@127.0.0.1 true < /dev/null 2> "$T/ssh.err"; then
      up=1; break
    fi
    if [ -n "$cpid" ] && ! kill -0 "$cpid" 2>/dev/null; then
      crc=0; wait "$cpid" 2>/dev/null || crc=$?; cpid=
      [ "$crc" -eq 0 ] || die "the guest's console did not take the run's keys: $(cat "$T/console.err")"
    fi
    if ! kill -0 "$vpid" 2>/dev/null; then
      wait "$vpid" 2>/dev/null || :
      vpid=
      if [ -n "$cpid" ]; then kill "$cpid" 2>/dev/null || :; wait "$cpid" 2>/dev/null || :; cpid=; fi
      grep -q hostfwd "$T/qemu.err" && break
      die "qemu exited before the guest came up: $(tail -5 "$T/qemu.err"; tail -20 "$T/serial.log" 2>/dev/null)"
    fi
    [ $(( $(date +%s) - started )) -lt "$limit" ] || die "no ssh to the guest after ${limit}s: $(tail -2 "$T/ssh.err"; tail -20 "$T/serial.log" 2>/dev/null)"
    sleep 3
  done
done
echo "guest: $os $arch $version up under $accel in $(( $(date +%s) - started ))s" >&2
rm -f "$T/host"
g() { ssh -F /dev/null -i "$T/key" -p "$port" -o UserKnownHostsFile="$T/known_hosts" -o StrictHostKeyChecking=yes \
        -o BatchMode=yes -o ConnectTimeout=30 -o ServerAliveInterval=30 -o LogLevel=ERROR root@127.0.0.1 "$@"; }
# spec: tests/guest-vm-test.sh -- the stamp is made a second after the workspace lands, so what the script
#       creates or changes is -cnewer than it and what it leaves alone is not: only that comes back
bg g 'mkdir -p /ws && tar -C /ws -xpf - && sleep 1 && touch /root/.guest-stamp' < "$T/in.tar" || die "cannot copy the workspace into the guest"
bg g 'cat > /root/.guest-script' < "$script" || die "cannot copy $script into the guest"
{
  printf 'GUEST_OS=%s GUEST_ARCH=%s GUEST_PACKAGES="%s"; export GUEST_OS GUEST_ARCH GUEST_PACKAGES\n' "$os" "$arch" "$packages"
  printf '%s\n' 'set -e; cd /ws'
  case "$os" in
    (freebsd) printf '%s\n' 'if [ -n "$GUEST_PACKAGES" ]; then env ASSUME_ALWAYS_YES=yes pkg install -q -y $GUEST_PACKAGES > /dev/null; fi' ;;
    # spec: https://cdn.netbsd.org/pub/pkgsrc/packages/NetBSD/ -- binary packages by uname -p and release
    #       (x86_64/11.1, aarch64/11.1); pkg_add of jq took 4s on pet (2026-12-23)
    # spec: https://man.openbsd.org/pkg_add.1 -- -I: no questions; the installer's /etc/installurl names the cdn
    (openbsd) printf '%s\n' 'if [ -n "$GUEST_PACKAGES" ]; then /usr/sbin/pkg_add -I $GUEST_PACKAGES > /dev/null; fi' ;;
    (netbsd)
      pkgsrc_host="$(guest_netbsd_pkgsrc_host)" || die "unsupported GUEST_NETBSD_PKGSRC_HOST" 64
      printf 'if [ -n "$GUEST_PACKAGES" ]; then env PKG_PATH="https://%s/pub/pkgsrc/packages/NetBSD/$(uname -p)/$(uname -r | cut -d_ -f1)/All" /usr/sbin/pkg_add $GUEST_PACKAGES > /dev/null; fi\n' "$pkgsrc_host" ;;
  esac
  printf '%s\n' 'exec sh -e /root/.guest-script < /dev/null'
} > "$T/runner"
rc=0
bg g 'sh -s' < "$T/runner" || rc=$?
# platform: NetBSD's tar fails on an empty list (11.1, a run that changed nothing in /ws, 2026-12-26), so none is made
out='cd /ws && find . ! -path . -cnewer /root/.guest-stamp -print0 > /root/.guest-changed && { [ ! -s /root/.guest-changed ] || tar -cf - --no-recursion --null -T /root/.guest-changed; }'
# platform: OpenBSD's tar has neither --null nor --no-recursion (8.0, 2026-12-23); pax -w -d reads names a
#           line each and does not descend, so a name holding a newline, counted apart, refuses the copy
[ "$os" != openbsd ] || out='cd /ws && find . ! -path . -cnewer /root/.guest-stamp > /root/.guest-changed && n=$(find . ! -path . -cnewer /root/.guest-stamp -print0 | tr -cd "\000" | wc -c) && [ "$n" -eq "$(wc -l < /root/.guest-changed)" ] && pax -w -d < /root/.guest-changed'
if bg g "$out" < /dev/null > "$T/out.tar"; then
  # spec: tests/guest-vm-test.sh -- the guest wrote this archive, so tarfile only reads it: nothing is
  #       extracted through it. Every member must be a regular file or a directory under a relative name
  #       with no .. and no duplicate, or the whole copy-back is refused before anything is written; so is
  #       a member whose path here passes through a symlink, or that is a file where here is a directory or
  #       the reverse. Files are written fresh into a stage in the workspace (rename(2) needs one
  #       filesystem, so $T cannot hold it), with modes masked to 0755 and no owner, and each is then
  #       renamed onto its target: a rename replaces the directory entry, so it never writes through a
  #       file here hardlinked elsewhere, or a symlink, and nothing here is removed first
  # platform: OpenBSD's pax -w -d given no names writes no bytes at all, not an empty archive (8.0, measured
  #           2026-12-24 by a run that changed nothing in /ws), so an empty copy-back is nothing to copy
  bg python3 -I - "$ws" "$T/out.tar" "$wstage" > /dev/null <<'PY' || die "refused, or could not, copy /ws back into $ws"
import os, stat, sys, tarfile
ws, archive, stage = sys.argv[1:]
if os.path.getsize(archive) == 0:
    sys.exit(0)
def refuse(why):
    sys.exit("guest: refused /ws from the guest: %s" % why)
with tarfile.open(archive) as t:
    ms, seen = [], set()
    for m in t.getmembers():
        n = m.name
        while n.startswith("./"):
            n = n[2:]
        n = n.rstrip("/")
        parts = n.split("/")
        if m.name.startswith("/"):
            refuse("%r is absolute" % m.name)
        if not n or any(c in ("", ".", "..") for c in parts):
            refuse("%r is not a plain relative name" % m.name)
        if parts[0].startswith(".guest-stage."):
            refuse("%r would land in the copy-back's own stage" % m.name)
        if not (m.isreg() or m.isdir()):
            refuse("%r is not a regular file or a directory (a link, a device or a fifo)" % m.name)
        if n in seen:
            refuse("%r appears twice" % m.name)
        seen.add(n)
        ms.append((n, m))
    for n, m in ms:
        parts = n.split("/")
        for k in range(1, len(parts) + (1 if m.isdir() else 0)):
            q = os.path.join(ws, *parts[:k])
            if os.path.islink(q):
                refuse("%r passes through the symlink %s here" % (m.name, q))
            if os.path.lexists(q) and not os.path.isdir(q):
                refuse("%r needs %s to be a directory, and here it is a file" % (m.name, q))
        q = os.path.join(ws, n)
        if m.isreg() and os.path.isdir(q) and not os.path.islink(q):
            refuse("%r is a file in the guest, and here %s is a directory" % (m.name, q))
    os.mkdir(stage, 0o700)
    for k, (n, m) in enumerate(ms):
        if m.isreg():
            src = t.extractfile(m)
            f = os.path.join(stage, str(k))
            with open(f, "xb") as out:
                while True:
                    b = src.read(1 << 20)
                    if not b:
                        break
                    out.write(b)
            os.chmod(f, (m.mode & 0o755) | 0o600)
    for k, (n, m) in enumerate(ms):
        q = os.path.join(ws, n)
        parts = n.split("/")
        for d in range(1, len(parts) + (1 if m.isdir() else 0)):
            p = os.path.join(ws, *parts[:d])
            if not os.path.isdir(p):
                os.mkdir(p, 0o755)
        if m.isreg():
            os.rename(os.path.join(stage, str(k)), q)
    os.rmdir(stage)
PY
else
  echo "guest: cannot copy /ws back out of the guest" >&2
  [ "$rc" -ne 0 ] || rc=1
fi
exit "$rc"
