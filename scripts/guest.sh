#!/bin/sh
# platform: host-agnostic -- a Linux row refuses (69) any host but Linux: a Linux guest of another arch runs under
#   qemu-user through binfmt_misc, which only Linux has (on macOS it is QUEUE's "Linux guest rows on macOS
#   (small Linux VM)"); the BSD rows (guest-vm.sh) run on a Linux or macOS host's qemu-system; there is no qemu
#   for 10.9
#   usage: guest.sh setup --os OS --arch ARCH
#          guest.sh fetch --os OS --arch ARCH [--version V]
#          guest.sh run --os OS --arch ARCH [--version V] [--packages "PKG..."] [--workspace DIR] SCRIPT
#          A freebsd or netbsd row is a virtual machine, not a chroot: guest.sh hands it to guest-vm.sh, whose header
#          says how it differs. fetch fetches the row's image verified and prints its cached path.
#          Runs SCRIPT (a file, POSIX sh -e) inside a guest of OS-ARCH that guest-images.pin names, with
#          the workspace (DIR, else the current directory) bind-mounted at /ws as the working directory:
#          what the script writes or deletes there is written or deleted in DIR, and what it leaves owned
#          by root and made or changed by the run is given back to the caller. The workspace must be the
#          caller's and not /. The guest is the host's root: the chroot is no sandbox, and it runs only
#          what you would run as root yourself. GUEST_OS and GUEST_ARCH are set inside; PKGs are
#          installed with the guest's own package manager first, and their postinsts start no daemon
#          (policy-rc.d). The exit status is the script's.
#          The guest has two mounts, the workspace and a /proc of its own, and /dev holds device nodes made in
#          its own tree. glibc finds a running program's $ORIGIN through /proc/self/exe, so without /proc a program
#          whose RUNPATH starts there cannot load its libraries. That /proc is of the guest's pid namespace, so it shows the
#          guest's processes alone, and read-only, so a script does not change the host's kernel settings by accident;
#          a host that refuses it gets no guest (69). Both mounts live in a mount namespace of the guest's own (unshare), with its
#          processes in a pid namespace whose init dies with unshare, and a watcher, as root, KILLs unshare
#          when guest.sh is signalled or gone, so no exit -- a signal, SIGKILL to guest.sh or its process
#          group included, or a failure -- leaves a mount or a guest process behind; the trap removes the
#          guest's tree on every exit it sees, and refuses to while anything is still mounted under it.
#          Rows: linux riscv64 (Ubuntu's ubuntu-base, glibc, as the family's Linux archives are built,
#          run with chroot under qemu-user); linux x86_64 and arm64 (the same ubuntu-base, run with chroot
#          natively on a Linux host of that arch, ubuntu-24.04 or ubuntu-24.04-arm, so a program sees only
#          the image's libraries, never the host's); freebsd, netbsd and openbsd, amd64 and arm64
#          (guest-vm.sh), whose amd64 may also be spelled as an archive spells it, x86_64.
#          guest-images.pin (GUEST_IMAGES_PIN overrides): one line per image, OS ARCH VERSION SHA256 URL
#          (a freebsd or netbsd line has no URL: guest-vm.sh derives it from the version); with no --version the
#          last line for OS ARCH wins. Images are fetched verified into
#          MAVERGREEN_GUEST_CACHE (default ${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen-guest).
#          A Linux guest needs root for chroot, unshare and its mounts: euid 0; or SUDO=COMMAND (empty for none); or
#          sudo -n, which guest.sh tries only under CI (CI set) or when asked (MAVERGREEN_ALLOW_SUDO=1;
#          scripts/lib/sudo-opt-in.sh), and otherwise
#          refuses, exit 69, so a developer's sudo is never used unasked. It also needs the
#          arch's binfmt_misc entry, enabled, with the F flag and a qemu at or above QEMU_FLOOR (8.2, Ubuntu
#          24.04's); the qemu version is logged, read from the binary the entry names (through its link,
#          when it is Debian's NAME-binfmt-P, which takes its first argument as the program), else from the
#          version of the dpkg package that owns it. setup installs that entry with apt-get: qemu-user-static
#          where the distro has it, else qemu-user and qemu-user-binfmt.
#          GUEST_CHROOT names another chroot (an absolute path: the guest's environment is reset), and
#          GUEST_OWNER_UID the host uid the guest's files have (default 0), for tests.
#          Exit 64 on a usage error or a row this has no image for, 69 when the host cannot run the guest
#          (naming what it needs), 1 when an image cannot be fetched or verified; else the script's status.
# spec: tests/guest-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
QEMU_FLOOR=8.2
PIN="${GUEST_IMAGES_PIN:-$SELF/guest-images.pin}"
BINFMT="${GUEST_BINFMT_DIR:-/proc/sys/fs/binfmt_misc}"
usage() {
  echo "usage: guest.sh setup|fetch --os OS --arch ARCH [--version V] | run --os OS --arch ARCH [--version V] [--packages \"PKG...\"] [--workspace DIR] SCRIPT" >&2
  exit 64
}
die() { echo "guest: $*" >&2; exit "${2:-1}"; }

[ $# -ge 1 ] || usage
cmd=$1; shift
os= arch= version= packages= ws=
while [ $# -gt 0 ]; do
  case "$1" in
    (--os) [ $# -ge 2 ] || usage; os=$2; shift 2 ;;
    (--arch) [ $# -ge 2 ] || usage; arch=$2; shift 2 ;;
    (--version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
    (--packages) [ $# -ge 2 ] || usage; packages=$2; shift 2 ;;
    (--workspace) [ $# -ge 2 ] || usage; ws=$2; shift 2 ;;
    (--) shift; break ;;
    (-*) usage ;;
    (*) break ;;
  esac
done
[ -n "$os" ] && [ -n "$arch" ] || usage
case "$cmd" in
  (setup|fetch) [ $# -eq 0 ] || usage ;;
  (run) [ $# -eq 1 ] || usage; script=$1; [ -f "$script" ] || die "no script $script" 64 ;;
  (*) usage ;;
esac

case "$os-$arch" in
  (linux-riscv64|linux-x86_64|linux-arm64) ;;
  (linux-amd64) die "spell the arch x86_64: the linux rows are named as the family's archives are" 64 ;;
  (linux-aarch64) die "spell the arch arm64: the linux rows are named as the family's archives are" 64 ;;
  (freebsd-x86_64|netbsd-x86_64|openbsd-x86_64) arch=amd64
    exec sh "$SELF/guest-vm.sh" "$cmd" "$os" "$arch" "$version" "$packages" "$ws" ${script+"$script"} ;;
  (freebsd-amd64|freebsd-arm64|netbsd-amd64|netbsd-arm64|openbsd-amd64|openbsd-arm64)
    exec sh "$SELF/guest-vm.sh" "$cmd" "$os" "$arch" "$version" "$packages" "$ws" ${script+"$script"} ;;
  (*) die "no $os-$arch guest: the rows are linux-x86_64, linux-arm64 and linux-riscv64, and freebsd, netbsd and openbsd, each amd64 or arm64" 64 ;;
esac
. "$SELF/guest-lib.sh"
. "$SELF/lib/sudo-opt-in.sh"
if [ "$cmd" = fetch ]; then
  line="$(guest_pin_row "$PIN" "$os" "$arch" "$version")"
  [ -n "$line" ] || die "guest-images.pin has no $os $arch ${version:-image}" 64
  set -f; set -- $line; set +f
  . "$SELF/mavericks_fetch.sh"
  cache="${MAVERGREEN_GUEST_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen-guest}"
  shipyard_fetch_verified "$5" "$4" "$cache" "$4.tar.gz" > /dev/null || die "cannot fetch $5 verified: ${shipyard_fetch_why:-}"
  printf '%s\n' "$cache/$4.tar.gz"
  exit 0
fi
case "$(uname -s)" in
  (Linux) ;;
  (Darwin) die "a Linux $arch guest needs a Linux host: on macOS it would need a small Linux VM, not built yet (QUEUE: Linux guest rows on macOS (small Linux VM)); the freebsd, netbsd and openbsd rows run here" 69 ;;
  (*) die "a Linux $arch guest needs a Linux host: qemu-user and binfmt_misc are Linux-only" 69 ;;
esac
case "$arch" in (x86_64) native=x86_64 ;; (arm64) native=aarch64 ;; (*) native= ;; esac
[ -z "$native" ] || [ "$(uname -m)" = "$native" ] \
  || die "a linux-$arch row runs natively, on a $native Linux host (ubuntu-24.04 for x86_64, ubuntu-24.04-arm for arm64), not on $(uname -m)" 69

if [ "$(id -u)" -eq 0 ]; then S=""
elif [ "${SUDO+set}" = set ]; then S="${SUDO:--}"
elif shipyard_sudo_asked; then
  if shipyard_sudo_n; then S="sudo -n"; else S=-; fi
else
  die "a Linux guest needs root for chroot and its mounts, and outside CI guest.sh runs sudo only when asked: run as root, or set MAVERGREEN_ALLOW_SUDO=1 to let it use sudo -n" 69
fi
[ "$S" != - ] || die "a Linux guest needs root for chroot and its mounts: run as root, or where sudo -n works" 69

if [ "$cmd" = setup ] && [ -n "$native" ]; then
  echo "guest: linux-$arch runs natively and needs no setup" >&2
  exit 0
fi
if [ "$cmd" = setup ]; then
  command -v apt-get > /dev/null 2>&1 || die "setup installs qemu's binfmt entries with apt-get, which this host lacks" 69
  $S env DEBIAN_FRONTEND=noninteractive apt-get update -qq > /dev/null || die "apt-get update failed"
  # platform: Ubuntu 26.04 keeps qemu-user-static only as a purely virtual name: apt-cache show exits 0 for it,
  #           and apt-get install finds no candidate (shipyard #188, 2026-12-23); madison lists only real versions
  if [ -n "$(apt-cache madison qemu-user-static 2> /dev/null)" ]; then p=qemu-user-static; else p="qemu-user qemu-user-binfmt"; fi
  $S env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $p > /dev/null || die "apt-get install $p failed"
  echo "guest: installed $p" >&2
  exit 0
fi

if [ -n "$native" ]; then
  echo "guest: $os-$arch natively, on $(uname -m)" >&2
else
entry="$BINFMT/qemu-$arch"
[ -f "$entry" ] || die "no binfmt_misc entry $entry: run guest.sh setup --os $os --arch $arch (as root, or with MAVERGREEN_ALLOW_SUDO=1)" 69
sed -n 1p "$entry" | grep -qx enabled || die "$entry is disabled" 69
flags="$(sed -n 's/^flags: *//p' "$entry")"
case "$flags" in (*F*) ;; (*) die "$entry has flags '$flags', not F: inside a chroot its interpreter must already be open (qemu-user-static, or qemu-user-binfmt)" 69 ;; esac
interp="$(sed -n 's/^interpreter *//p' "$entry")"
real="$(readlink -f "$interp" 2>/dev/null)" || real="$interp"
qv=
case "$real" in
  (*-binfmt-P) ;;
  (*) qv="$("$real" --version 2>/dev/null | sed -n '1s/.* version \([0-9][0-9.]*\).*/\1/p')" ;;
esac
if [ -z "$qv" ] && command -v dpkg-query > /dev/null 2>&1; then
  pkg="$(dpkg-query -S "$real" 2>/dev/null | sed -n '1s/:.*//p')"
  [ -z "$pkg" ] || qv="$(dpkg-query -W -f '${Version}' "$pkg" 2>/dev/null | sed -n 's/^\([0-9]*:\)\{0,1\}\([0-9][0-9.]*\).*/\2/p')"
fi
[ -n "$qv" ] || die "cannot read the version of $interp ($real): neither it nor a dpkg package that owns it says" 69
lowest="$(printf '%s\n%s\n' "$QEMU_FLOOR" "$qv" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)"
[ "$lowest" = "$QEMU_FLOOR" ] || die "$interp is qemu $qv, below the floor $QEMU_FLOOR" 69
echo "guest: $os-$arch under qemu $qv ($interp, flags $flags)" >&2
fi

line="$(guest_pin_row "$PIN" "$os" "$arch" "$version")"
[ -n "$line" ] || die "guest-images.pin has no $os $arch ${version:-image}" 64
set -f
set -- $line
set +f
version=$3 sha=$4 url=$5
. "$SELF/mavericks_fetch.sh"
cache="${MAVERGREEN_GUEST_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen-guest}"
shipyard_fetch_verified "$url" "$sha" "$cache" "$sha.tar.gz" > /dev/null || die "cannot fetch $url verified: ${shipyard_fetch_why:-}"
image="$cache/$sha.tar.gz"
echo "guest: image $os $arch $version ($sha)" >&2

ws="${ws:-$PWD}"
[ -d "$ws" ] || die "no workspace $ws" 64
ws="$(cd "$ws" && pwd -P)"
[ "$ws" != / ] || die "the workspace may not be /: the guest runs as root on it" 64
[ "$(stat -c %u "$ws")" = "$(id -u)" ] || die "the workspace $ws is not $(id -un)'s: the guest runs as root on it, so it must be yours" 64
command -v unshare > /dev/null 2>&1 || die "a Linux guest needs unshare (util-linux) to keep its mount to itself" 69
_tmp="${TMPDIR:-/tmp}"
T="$(mktemp -d "${_tmp%/}/guest.XXXXXX")" || die "cannot make a temporary directory"
R="$T/root"
# platform: /proc/mounts writes a space in a path as \040, a tab as \011 and a backslash as \134
Tm="$(printf '%s' "$T" | sed 's/\\/\\134/g; s/ /\\040/g; s/	/\\011/g')"
cleanup() {
  # spec: tests/guest-test.sh -- ignore signals first: a second one mid-cleanup would exit with the tree still there
  trap '' HUP INT TERM
  if [ -n "${gpid:-}" ]; then kill -TERM "$gpid" 2>/dev/null || :; wait "$gpid" 2>/dev/null || :; fi
  # spec: tests/guest-test.sh -- the bind lives in the guest's own mount namespace, which is what keeps
  #       rm off the workspace; this host-namespace check is a backstop that should never fire
  if grep -qF " $Tm/" /proc/mounts 2>/dev/null; then
    $S umount "$R/ws" 2>/dev/null || $S umount -l "$R/ws" 2>/dev/null || :
  fi
  if grep -qF " $Tm/" /proc/mounts 2>/dev/null; then
    echo "guest: left $T in place: something is still mounted under it" >&2
  else
    $S rm -rf --one-file-system "$T" 2>/dev/null || :
  fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$R"
$S tar -xzpf "$image" -C "$R" --exclude='./dev/*' --exclude='dev/*' --exclude='./proc/*' --exclude='proc/*' || die "cannot unpack $image"
$S mkdir -p "$R/ws" "$R/dev" "$R/proc"
for n in null:1:3 zero:1:5 full:1:7 random:1:8 urandom:1:9 tty:5:0; do
  d="${n%%:*}" mm="${n#*:}"
  $S mknod -m 666 "$R/dev/$d" c "${mm%:*}" "${mm#*:}" || die "cannot make $R/dev/$d" 69
done
# spec: Debian/invoke-rc.d -- policy-rc.d exiting 101 forbids every service action, so a package's
#       postinst starts no daemon, which here would run as the host's root
$S sh -c 'mkdir -p "${1%/*}" && printf "#!/bin/sh\nexit 101\n" > "$1" && chmod 755 "$1"' guest-policy "$R/usr/sbin/policy-rc.d" \
  || die "cannot write the guest's policy-rc.d"
$S cp "$script" "$R/.guest-script" || die "cannot copy $script into the guest"
[ ! -f /etc/resolv.conf ] || $S cp -L /etc/resolv.conf "$R/etc/resolv.conf" 2>/dev/null || :
inner='set -e; set -f; cd /ws; if [ -n "$GUEST_PACKAGES" ]; then apt-get update -qq > /dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $GUEST_PACKAGES > /dev/null; fi; set +f; exec sh -e /.guest-script'
# spec: util-linux/unshare -- --propagation private keeps the mounts out of the host's namespace; --kill-child
#       kills the pid namespace's init, and so every guest process, when unshare dies, however it dies
ns='mount --bind "$1" "$2/ws" || exit 69
mount -t proc -o ro,nosuid,nodev,noexec proc "$2/proc" || { echo "guest: cannot mount the guest'\''s /proc, which its programs need to find libraries beside them" >&2; exit 69; }
shift 2; exec "$@"'
: > "$T/stamp"
rc=0
$S /bin/sh -c "$guest_watch" guest-watch "$$" unshare --mount --propagation private --pid --fork --kill-child -- /bin/sh -c "$ns" guest-ns "$ws" "$R" \
  env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 \
  GUEST_OS="$os" GUEST_ARCH="$arch" GUEST_PACKAGES="$packages" "${GUEST_CHROOT:-chroot}" "$R" /bin/sh -c "$inner" &
gpid=$!
wait "$gpid" || rc=$?
gpid=
[ "$(id -u)" -eq 0 ] || $S find "$ws" -xdev -uid "${GUEST_OWNER_UID:-0}" -cnewer "$T/stamp" -exec chown -h "$(id -u):$(id -g)" {} + \
  || die "cannot give the guest's files in $ws back to $(id -un)"
exit "$rc"
