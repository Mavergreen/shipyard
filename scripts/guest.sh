#!/bin/sh
# platform: host-agnostic -- it refuses (69) any host but Linux: a Linux guest of another arch runs under
#   qemu-user through binfmt_misc, which only Linux has; there is no qemu for 10.9, and a modern Mac runs
#   the BSD guests (phase 2) but not these
#   usage: guest.sh setup --os linux --arch ARCH
#          guest.sh run --os OS --arch ARCH [--version V] [--packages "PKG..."] [--workspace DIR] SCRIPT
#          Runs SCRIPT (a file, POSIX sh -e) inside a guest of OS-ARCH that guest-images.pin names, with
#          the workspace (DIR, else the current directory) bind-mounted at /ws as the working directory:
#          what the script writes or deletes there is written or deleted in DIR, and what it leaves owned
#          by root and made or changed by the run is given back to the caller. The workspace must be the
#          caller's and not /. The guest is the host's root: the chroot is no sandbox, and it runs only
#          what you would run as root yourself. GUEST_OS and GUEST_ARCH are set inside; PKGs are
#          installed with the guest's own package manager first, and their postinsts start no daemon
#          (policy-rc.d). The exit status is the script's.
#          The workspace is the only mount: /dev holds device nodes made in the guest's own tree, and
#          there is no /proc. The mount lives in a mount namespace of its own (unshare), with the guest's
#          processes in a pid namespace whose init dies with unshare, and a watcher, as root, KILLs unshare
#          when guest.sh is signalled or gone, so no exit -- a signal, SIGKILL to guest.sh or its process
#          group included, or a failure -- leaves a mount or a guest process behind; the trap removes the
#          guest's tree on every exit it sees, and refuses to while anything is still mounted under it.
#          Rows: linux riscv64 (Ubuntu's ubuntu-base, glibc, as the family's Linux archives are built,
#          run with chroot under qemu-user). linux x86_64 and arm64 are not guests: they run on
#          ubuntu-24.04 and ubuntu-24.04-arm. freebsd, netbsd and openbsd come with phase 2.
#          guest-images.pin (GUEST_IMAGES_PIN overrides): one line per image, OS ARCH VERSION SHA256 URL;
#          with no --version the last line for OS ARCH wins. Images are fetched verified into
#          MAVERGREEN_GUEST_CACHE (default ${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen-guest).
#          A Linux guest needs root (euid 0, or sudo -n; SUDO= overrides) for chroot, unshare and its mount, and the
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
  echo "usage: guest.sh setup --os linux --arch ARCH | run --os OS --arch ARCH [--version V] [--packages \"PKG...\"] [--workspace DIR] SCRIPT" >&2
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
  (setup) [ $# -eq 0 ] || usage ;;
  (run) [ $# -eq 1 ] || usage; script=$1; [ -f "$script" ] || die "no script $script" 64 ;;
  (*) usage ;;
esac

case "$os-$arch" in
  (linux-riscv64) ;;
  (linux-x86_64|linux-amd64|linux-arm64|linux-aarch64)
    die "$os-$arch is not a guest: run it on ubuntu-24.04 (x86_64) or ubuntu-24.04-arm (arm64) itself" 64 ;;
  (freebsd-*|netbsd-*|openbsd-*)
    die "$os-$arch guests come with phase 2 (QUEUE 349): pinned KVM images from Mavergreen/guest-images" 64 ;;
  (*) die "no $os-$arch guest: the rows are linux-riscv64, and freebsd, netbsd and openbsd on amd64 and arm64 (phase 2)" 64 ;;
esac
[ "$(uname -s)" = Linux ] || die "a Linux $arch guest needs a Linux host: qemu-user and binfmt_misc are Linux-only" 69

if [ "$(id -u)" -eq 0 ]; then S=""
elif command -v sudo > /dev/null 2>&1 && sudo -n true > /dev/null 2>&1; then S="sudo -n"
else S=-; fi
[ "$(id -u)" -eq 0 ] || [ "${SUDO+set}" != set ] || S="${SUDO:--}"
[ "$S" != - ] || die "a Linux guest needs root for chroot and its mounts: run as root, or where sudo -n works" 69

if [ "$cmd" = setup ]; then
  command -v apt-get > /dev/null 2>&1 || die "setup installs qemu's binfmt entries with apt-get, which this host lacks" 69
  $S env DEBIAN_FRONTEND=noninteractive apt-get update -qq > /dev/null || die "apt-get update failed"
  if apt-cache show qemu-user-static > /dev/null 2>&1; then p=qemu-user-static; else p="qemu-user qemu-user-binfmt"; fi
  $S env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $p > /dev/null || die "apt-get install $p failed"
  echo "guest: installed $p" >&2
  exit 0
fi

entry="$BINFMT/qemu-$arch"
[ -f "$entry" ] || die "no binfmt_misc entry $entry: run guest.sh setup --os $os --arch $arch (as root or with sudo)" 69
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

line="$(awk -v o="$os" -v a="$arch" -v v="$version" '$1 == o && $2 == a && (v == "" || $3 == v)' "$PIN" | tail -1)"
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
$S mkdir -p "$R/ws" "$R/dev"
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
# spec: util-linux/unshare -- --propagation private keeps the bind out of the host's namespace; --kill-child
#       kills the pid namespace's init, and so every guest process, when unshare dies, however it dies
ns='mount --bind "$1" "$2/ws" || exit 69; shift 2; exec "$@"'
# platform: sudo runs its command in a session of its own and unshare --fork does not end its child on
#           TERM (GHA ubuntu-24.04, measured 2026-12-23), so neither a signal to guest.sh's process group
#           nor one relayed through sudo reaches the guest; this watcher, as root, KILLs unshare (and so,
#           through --kill-child, the guest) on HUP, INT or TERM, and once guest.sh ($1) is gone: its
#           /proc stat says Z, or its start time (field 22, proc(5)) is not the one it had, since root's
#           kill -0 succeeds on a zombie; the trap is set before the fork and kills $! until $u is set
watch="$(cat <<'W'
p=$1; shift
stat_of() { s="$(cat "/proc/$p/stat" 2>/dev/null)" || return 1; s="${s##*) }"; set -f; set -- $s; set +f; echo "$1 ${20}"; }
st="$(stat_of)" || exit 70
st="${st#* }"
alive() { now="$(stat_of)" || return 1; [ "${now%% *}" != Z ] && [ "${now#* }" = "$st" ]; }
u=
# spec: tests/guest-test.sh -- trap before the fork: a TERM between the fork and the trap would orphan unshare
trap 't="${u:-$!}"; [ -z "$t" ] || { kill -KILL "$t" 2>/dev/null; wait "$t"; }; exit 143' HUP INT TERM
"$@" &
u=$!
while kill -0 "$u" 2>/dev/null; do
  alive || { kill -KILL "$u" 2>/dev/null; break; }
  sleep 1 &
  wait $!
done
wait "$u"
W
)"
: > "$T/stamp"
rc=0
$S /bin/sh -c "$watch" guest-watch "$$" unshare --mount --propagation private --pid --fork --kill-child -- /bin/sh -c "$ns" guest-ns "$ws" "$R" \
  env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 \
  GUEST_OS="$os" GUEST_ARCH="$arch" GUEST_PACKAGES="$packages" "${GUEST_CHROOT:-chroot}" "$R" /bin/sh -c "$inner" &
gpid=$!
wait "$gpid" || rc=$?
gpid=
[ "$(id -u)" -eq 0 ] || $S find "$ws" -xdev -uid "${GUEST_OWNER_UID:-0}" -cnewer "$T/stamp" -exec chown -h "$(id -u):$(id -g)" {} + \
  || die "cannot give the guest's files in $ws back to $(id -un)"
exit "$rc"
