#!/bin/sh
# platform: host-agnostic -- the refusals run anywhere; the guest cases run only on Linux, with sudo,
#   chroot, mknod and qemu stubbed, so no root and no binfmt entry are needed
#   usage: guest-test.sh
#          guest.sh refuses rows it has no guest for, hosts that cannot run one and binfmt entries it
#          cannot trust, reads the version of a qemu behind Debian's binfmt-P wrapper, picks its image
#          from the pin, verifies it, and runs the script in the workspace, bound at /ws, returning the
#          script's status; a run killed by TERM, or KILL to its process group, leaves no guest process
#          and no mount. The guest has a /proc of its own, read-only, and none means no guest (exit 69).
#          setup installs qemu-user-static where the distro has a version of it, else
#          qemu-user and qemu-user-binfmt (26.04 keeps qemu-user-static only as a virtual name).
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
expect "linux-amd64" 64 "spell the arch x86_64" run --os linux --arch amd64 "$w/s.sh"
expect "linux-aarch64" 64 "spell the arch arm64" run --os linux --arch aarch64 "$w/s.sh"
expect "an unknown row" 64 "the rows are linux-x86_64, linux-arm64 and linux-riscv64, and freebsd, netbsd and openbsd, each amd64 or arm64" run --os plan9 --arch mips "$w/s.sh"
echo "ok: guest.sh refuses rows it has no guest for"
if [ "$(uname -s)" != Linux ]; then
  expect "a Mac" 69 "needs a Linux host" run --os linux --arch riscv64 "$w/s.sh"
  if [ "$(uname -s)" = Darwin ]; then
    expect "a Linux row on a Mac" 69 "(QUEUE: Linux guest rows on macOS (small Linux VM)); the freebsd, netbsd and openbsd rows run here" run --os linux --arch x86_64 "$w/s.sh"
  fi
  echo "ok: a Linux guest needs a Linux host, and on a Mac says which item builds it (the rest runs on Linux)"
  exit 0
fi


mkdir -p "$w/bin" "$w/binfmt" "$w/cache" "$w/img/bin" "$w/img/etc" "$w/img/dev" "$w/img/proc" "$w/ws" "$w/tmp" "$w/libexec"
# platform: where an unprivileged user namespace works (pet), unshare -r gives the guest's namespaces and
#           its bind for real; where it does not (GHA 24.04's AppArmor), unshare and mount are stand-ins;
#           fakesudo starts its command in a session of its own, as sudo does
#           A container may allow the namespace and still refuse it a proc mount (its own /proc is masked); then
#           both are stand-ins too, and the ok lines say which it was
real= why="no unprivileged user namespace here"
if unshare -r --mount --propagation private --pid --fork --kill-child true > /dev/null 2>&1; then
  mkdir "$w/probe"
  if unshare -r --mount --propagation private --pid --fork --kill-child mount -t proc proc "$w/probe" > /dev/null 2>&1; then real=1
  else why="this host refuses a proc mount in an unprivileged user namespace"; fi
fi
printf '#!/bin/sh\nexec setsid -w "$@"\n' > "$w/bin/fakesudo"
if [ -n "$real" ]; then
  printf '#!/bin/sh\nexec %s -r "$@"\n' "$(command -v unshare)" > "$w/bin/unshare"
else
  cat > "$w/bin/unshare" <<'SH'
#!/bin/sh
while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done
shift
exec "$@"
SH
  cat > "$w/bin/mount" <<'SH'
#!/bin/sh
case "$1" in
  (--bind) rmdir "$3" && ln -s "$2" "$3" ;;
  (-t) [ "$2 $3 $4 $5" = "proc -o ro,nosuid,nodev,noexec proc" ] && [ -d "$6" ] || exit 99 ;;
  (*) exit 99 ;;
esac
SH
fi
printf '#!/bin/sh\ntouch "$3"\n' > "$w/bin/mknod"
printf '#!/bin/sh\nshift 2\nfor f in "$@"; do echo "${f##*/}"; done >> "%s/chowned"\n' "$w" > "$w/bin/chown"
printf '#!/bin/sh\necho "qemu-riscv64 version ${QV:-8.2.2} (Debian 1:8.2.2+ds-0ubuntu1)"\n' > "$w/bin/qemu"
printf '#!/bin/sh\necho "wrapper: no such program $1" >&2; exit 1\n' > "$w/libexec/riscv64-binfmt-P"
cat > "$w/bin/dpkg-query" <<'SH'
#!/bin/sh
case "$1" in
  (-S) [ -n "${DPKG_VERSION:-}" ] && echo "qemu-user-static: $2" ;;
  (-W) [ -n "${DPKG_VERSION:-}" ] && printf '%s' "$DPKG_VERSION" ;;
esac
SH
cat > "$w/bin/chroot" <<'SH'
#!/bin/sh
# spec: tests/guest-test.sh -- stands in for chroot R /bin/sh -c CMD by running CMD with / meaning R;
#       the environment is reset, so the log is found from R ($w/tmp/guest.X/root)
R=$1; shift
[ "$1" = /bin/sh ] && [ "$2" = -c ] || { echo "stub chroot: unexpected: $*" >&2; exit 99; }
cmd="$(printf '%s' "$3" | sed "s|/ws|$R/ws|g; s|/\.guest-script|$R/.guest-script|g")"
export GUEST_R="$R"
echo "chroot $R GUEST_OS=$GUEST_OS GUEST_ARCH=$GUEST_ARCH PATH=$PATH" >> "$(dirname "$(dirname "$(dirname "$R")")")/calls"
exec /bin/sh -c "$cmd"
SH
cat > "$w/bin/apt-get" <<'SH'
#!/bin/sh
[ "$1" = update ] || echo "apt-get $*" >> "$APT_LOG"
SH
cat > "$w/bin/apt-cache" <<'SH'
#!/bin/sh
# spec: tests/guest-test.sh -- show answers 0 for a purely virtual name, as 26.04's does for qemu-user-static
case "$1" in
  (show) exit 0 ;;
  (madison) [ -n "${APT_STATIC:-}" ] && echo "$2 | $APT_STATIC | http://archive.ubuntu.com/ubuntu noble/universe amd64 Packages" ;;
esac
exit 0
SH
chmod +x "$w/bin/"* "$w/libexec/"*
entry() { printf '%s\ninterpreter %s\nflags: %s\noffset 0\n' "$1" "${3:-$w/bin/qemu}" "$2" > "$w/binfmt/qemu-riscv64"; }
printf 'guest root\n' > "$w/img/etc/os-release"
(cd "$w/img" && tar -czf "$w/image.tar.gz" .) || exit 1
if command -v sha256sum > /dev/null 2>&1; then sha="$(sha256sum < "$w/image.tar.gz" | cut -c1-64)"; else sha="$(shasum -a 256 < "$w/image.tar.gz" | cut -c1-64)"; fi
cp "$w/image.tar.gz" "$w/cache/$sha.tar.gz"
printf 'linux riscv64 24.04.4 %s https://example.invalid/old.tar.gz\nlinux riscv64 24.04.5 %s https://example.invalid/new.tar.gz\n' "$(printf '0%.0s' $(seq 64))" "$sha" > "$w/pin"
PATH="$w/bin:$PATH" SUDO="$w/bin/fakesudo" GUEST_BINFMT_DIR="$w/binfmt" GUEST_IMAGES_PIN="$w/pin" \
  MAVERGREEN_GUEST_CACHE="$w/cache" GUEST_CHROOT="$w/bin/chroot" TMPDIR="$w/tmp" GUEST_TEST_REAL="$real"
export PATH SUDO GUEST_BINFMT_DIR GUEST_IMAGES_PIN MAVERGREEN_GUEST_CACHE GUEST_CHROOT TMPDIR GUEST_TEST_REAL

if [ "$(id -u)" -ne 0 ]; then
  SUDO= expect "no root and no sudo" 69 "needs root" run --os linux --arch riscv64 "$w/s.sh"
  # spec: scripts/guest.sh "A Linux guest needs root" -- outside CI sudo -n is never tried unasked; a sudo that
  #       would succeed records each call, so a refusal proves it never ran
  mkdir -p "$w/sudobin"
  printf '#!/bin/sh\necho "$*" >> "%s/sudo-calls"\n[ "$1" = -n ] && shift\nexec "$@"\n' "$w" > "$w/sudobin/sudo"
  chmod +x "$w/sudobin/sudo"
  (
    unset SUDO CI MAVERGREEN_ALLOW_SUDO
    PATH="$w/sudobin:$PATH"; export PATH
    expect "a developer's sudo, unasked" 69 "set MAVERGREEN_ALLOW_SUDO=1 to let it use sudo -n" run --os linux --arch riscv64 "$w/s.sh"
    expect "setup, a developer's sudo, unasked" 69 "set MAVERGREEN_ALLOW_SUDO=1 to let it use sudo -n" setup --os linux --arch riscv64
    expect "a BSD setup, a developer's sudo, unasked" 69 "set MAVERGREEN_ALLOW_SUDO=1 to let it use sudo -n" setup --os freebsd --arch amd64
    [ ! -e "$w/sudo-calls" ] || fail "sudo ran unasked: $(cat "$w/sudo-calls")"
    APT_LOG="$w/apt-sudo"; export APT_LOG
    APT_STATIC=1:8.2.2+ds-0ubuntu1 MAVERGREEN_ALLOW_SUDO=1 expect "setup, asked to use sudo" 0 "installed qemu-user-static" setup --os linux --arch riscv64
    grep -qx -- "-n true" "$w/sudo-calls" || fail "asked, setup tries sudo -n: $(cat "$w/sudo-calls" 2> /dev/null)"
    grep -q -- "^-n .*apt-get install" "$w/sudo-calls" || fail "asked, setup installs through sudo -n: $(cat "$w/sudo-calls")"
    rm -f "$w/sudo-calls" "$w/apt-sudo"
    GUEST_ALLOW_SUDO=1 expect "guest.sh's first name for asking, gone" 69 "set MAVERGREEN_ALLOW_SUDO=1 to let it use sudo -n" setup --os linux --arch riscv64
    [ ! -e "$w/sudo-calls" ] || fail "GUEST_ALLOW_SUDO is gone, yet sudo ran: $(cat "$w/sudo-calls")"
    APT_STATIC=1:8.2.2+ds-0ubuntu1 CI=true expect "setup under CI" 0 "installed qemu-user-static" setup --os linux --arch riscv64
    grep -q -- "^-n .*apt-get install" "$w/sudo-calls" || fail "under CI, setup installs through sudo -n: $(cat "$w/sudo-calls" 2> /dev/null)"
    rm -f "$w/sudo-calls" "$w/apt-sudo"
  ) || exit 1
  echo "ok: outside CI guest.sh uses sudo only when asked (MAVERGREEN_ALLOW_SUDO=1), and under CI as before"
fi
APT_LOG="$w/apt"; export APT_LOG
APT_STATIC=1:8.2.2+ds-0ubuntu1 expect "setup where qemu-user-static has a version" 0 "installed qemu-user-static" setup --os linux --arch riscv64
grep -qx "apt-get install -y -qq --no-install-recommends qemu-user-static" "$w/apt" || fail "setup on 24.04 installed: $(cat "$w/apt")"
rm -f "$w/apt"
expect "setup where qemu-user-static is only a virtual name" 0 "installed qemu-user qemu-user-binfmt" setup --os linux --arch riscv64
grep -qx "apt-get install -y -qq --no-install-recommends qemu-user qemu-user-binfmt" "$w/apt" || fail "setup on 26.04 installed: $(cat "$w/apt")"
echo "ok: setup installs qemu-user-static where it has a version, else qemu-user and qemu-user-binfmt"
expect "no binfmt entry" 69 "guest.sh setup --os linux --arch riscv64" run --os linux --arch riscv64 "$w/s.sh"
entry disabled POF; expect "a disabled entry" 69 "is disabled" run --os linux --arch riscv64 "$w/s.sh"
entry enabled PO; expect "no F flag" 69 "not F" run --os linux --arch riscv64 "$w/s.sh"
entry enabled POF; QV=7.2.0 expect "an old qemu" 69 "below the floor 8.2" run --os linux --arch riscv64 "$w/s.sh"
entry enabled POF "$w/libexec/riscv64-binfmt-P"
expect "a binfmt-P wrapper no package owns" 69 "cannot read the version" run --os linux --arch riscv64 "$w/s.sh"
DPKG_VERSION=1:7.2.0+ds-1 expect "a binfmt-P wrapper of an old package" 69 "qemu 7.2.0, below the floor" run --os linux --arch riscv64 "$w/s.sh"
mkdir "$w/deb"; ln -s "$w/bin/qemu" "$w/deb/riscv64-binfmt-P"
entry enabled POF "$w/deb/riscv64-binfmt-P"
QV=9.1.0 expect "Debian's binfmt-P, a link to qemu" 64 "no workspace" run --os linux --arch riscv64 --workspace "$w/none" "$w/s.sh"
grep -q "under qemu 9.1.0 ($w/deb/riscv64-binfmt-P" "$w/err" || fail "reads the version through the link: $(cat "$w/err")"
entry enabled POF "$w/libexec/riscv64-binfmt-P"
echo "ok: guest.sh refuses a host with no root, or no trustworthy binfmt entry, and reads a wrapped qemu's version"

# spec: scripts/guest.sh -- a linux x86_64 or arm64 row is the pinned ubuntu-base, chrooted natively: no binfmt
#       entry, and only on a host of that arch
case "$(uname -m)" in x86_64) na=x86_64 other=arm64 ;; aarch64) na=arm64 other=x86_64 ;; *) na= ;; esac
if [ -n "$na" ]; then
  printf 'linux %s 24.04.5 %s https://example.invalid/native.tar.gz\n' "$na" "$sha" >> "$w/pin"
  rm -f "$w/binfmt/qemu-$na"
  expect "a native row" 64 "no workspace" run --os linux --arch "$na" --workspace "$w/none" "$w/s.sh"
  grep -qF "guest: linux-$na natively" "$w/err" || fail "a native row says so: $(cat "$w/err")"
  expect "a native row needs no setup" 0 "runs natively and needs no setup" setup --os linux --arch "$na"
  expect "another arch's native row" 69 "runs natively, on a" run --os linux --arch "$other" "$w/s.sh"
  echo "ok: a linux $na row runs natively, with no binfmt entry, and only on a $na host"
fi

DPKG_VERSION=1:8.2.2+ds-0ubuntu1.20; export DPKG_VERSION
GUEST_OWNER_UID="$(id -u)"; export GUEST_OWNER_UID
printf 'in\n' > "$w/ws/in"; printf 'gone\n' > "$w/ws/old"; printf 'mine\n' > "$w/ws/keep"
: > "$w/chowned"
cat > "$w/s.sh" <<'SH'
cat in > out
echo "$GUEST_OS $GUEST_ARCH" >> out
rm old
"$GUEST_R/usr/sbin/policy-rc.d" && exit 9
[ $? -eq 101 ] || exit 8
cat /etc/os-release > /dev/null
[ -e /dev/null ]
if [ -d "$GUEST_R/proc/self" ]; then
  read -r p _ < "$GUEST_R/proc/self/stat"
  echo "pid $p is $$" >> proc-seen
  echo "marked $(cat "$GUEST_R"/proc/[0-9]*/cmdline | tr '\000' ' ' | grep -c 'sleep 4[7]47')" >> proc-seen
  echo "mount $(grep -F "$GUEST_R/proc " "$GUEST_R/proc/self/mountinfo" | cut -d' ' -f6)" >> proc-seen
fi
exit 3
SH
: > "$w/calls"
sleep 4747 & marker=$!
expect "the guest runs" 3 "under qemu 8.2.2" run --os linux --arch riscv64 --workspace "$w/ws" "$w/s.sh"
kill "$marker"
grep -q "image linux riscv64 24.04.5 ($sha)" "$w/err" || fail "the last pin line wins: $(cat "$w/err")"
[ "$(cat "$w/ws/out")" = "in
linux riscv64" ] || fail "the workspace is the guest's /ws: $(cat "$w/ws/out" 2>&1)"
[ ! -e "$w/ws/old" ] || fail "a file the guest deletes in /ws is deleted"
grep -q "^chroot .*/root GUEST_OS=linux GUEST_ARCH=riscv64 PATH=/usr/local/sbin:" "$w/calls" || fail "chroots with a clean environment: $(cat "$w/calls")"
[ -z "$(ls "$w/tmp")" ] || fail "leaves nothing in TMPDIR: $(ls "$w/tmp")"
grep -qx out "$w/chowned" || fail "gives back a file the guest made: $(cat "$w/chowned")"
! grep -qx -e keep -e in "$w/chowned" || fail "gives back only what the run made or changed, never a file it left alone: $(cat "$w/chowned")"
echo "ok: the script runs in the workspace, and its status is returned; only what it made is given back"
if [ -n "$real" ]; then
  # spec: scripts/guest.sh "a /proc of its own" -- the pid it shows is the guest's own, a host process is not in it,
  #       and it is mounted read-only
  [ -f "$w/ws/proc-seen" ] || fail "the guest has no /proc"
  read -r _ p _ q < "$w/ws/proc-seen"
  [ "$p" = "$q" ] || fail "the guest's /proc is not its own pid namespace's: $(cat "$w/ws/proc-seen")"
  grep -qx 'marked 0' "$w/ws/proc-seen" || fail "the guest's /proc shows a host process: $(cat "$w/ws/proc-seen")"
  grep -q '^mount ro,nosuid,nodev,noexec' "$w/ws/proc-seen" || fail "the guest's /proc is mounted ro,nosuid,nodev,noexec: $(cat "$w/ws/proc-seen")"
  echo "ok: the guest's /proc is its own, read-only, and shows no host process"
else
  echo "SKIP: the guest's own /proc is not checked here: $why (CI checks it as root, tests/guest/proc.sh)"
fi
mkdir "$w/noproc"
printf '#!/bin/sh\n[ "$1" != -t ] || { echo "mount: refused" >&2; exit 32; }\nPATH="%s"; exec mount "$@"\n' "$PATH" > "$w/noproc/mount"
chmod +x "$w/noproc/mount"; rm -f "$w/ws/out"
PATH="$w/noproc:$PATH" expect "a refused proc mount" 69 "cannot mount the guest's /proc" run --os linux --arch riscv64 --workspace "$w/ws" "$w/s.sh"
[ ! -e "$w/ws/out" ] || fail "a guest with no /proc runs nothing"
[ -z "$(ls "$w/tmp")" ] || fail "a refused proc mount leaves nothing in TMPDIR: $(ls "$w/tmp")"
echo "ok: a guest that cannot have its /proc does not run"

expect "the workspace /" 64 "may not be /" run --os linux --arch riscv64 --workspace / "$w/s.sh"
if [ "$(id -u)" -ne 0 ]; then
  expect "a workspace not the caller's" 64 "is not $(id -un)'s" run --os linux --arch riscv64 --workspace /usr "$w/s.sh"
fi
echo "ok: the workspace must be the caller's, and not /"

# platform: a killed run (env kill: dash's builtin takes no -PGID): TERM to guest.sh (its trap ends the
#           guest), KILL to unshare alone (its pid namespace dies with it) and KILL to guest.sh's process
#           group (a cancelled job; the guest, in fakesudo's session, outlives it but for the watcher), and
#           KILL to guest.sh alone, left unreaped (a zombie, which root's kill -0 would call alive);
#           none may leave a guest process or a mount, and the first two not the tree; each ends in 10s,
#           not when the guest's sleep would
cat > "$w/s.sh" <<'SH'
touch started
exec sleep 47
SH
# platform: the bind is in the guest's own mount namespace, so it shows only in its processes' mountinfo
binds() { cat /proc/[0-9]*/mountinfo 2>/dev/null | grep -cF "$w/tmp/" || :; }
nomount() { [ "$(binds)" -eq 0 ] || fail "$1 leaves a mount in some namespace"; }
gone() {  # spec: $1 = label; waits up to 10s for the guest's sleep to end
  i=0
  while ps -eo args= | grep -qx 'sleep 47'; do
    i=$((i + 1)); [ "$i" -le 20 ] || fail "$1 leaves the guest running"; sleep 0.5
  done
}
started() { i=0; while [ ! -f "$w/ws/started" ]; do i=$((i + 1)); [ "$i" -le 40 ] || fail "the guest never started: $(cat "$w/err")"; sleep 0.25; done; }
for sig in TERM unshare zombie KILL; do
  rm -f "$w/ws/started"
  if [ "$sig" = zombie ]; then
    # platform: dash reaps a background child whenever it forks another, so a zombie needs a parent
    #           that never waits: this one execs sleep
    setsid sh -c 'sh "$1" run --os linux --arch riscv64 --workspace "$2" "$3" > /dev/null 2> "$4" & echo $! > "$5"; exec sleep 30' \
      guest-parent "$G" "$w/ws" "$w/s.sh" "$w/err" "$w/gpid" &
    parent=$!
    started
    pid="$(cat "$w/gpid")"
  else
    setsid sh "$G" run --os linux --arch riscv64 --workspace "$w/ws" "$w/s.sh" > /dev/null 2> "$w/err" &
    pid=$!
    started
  fi
  [ -z "$real" ] || [ "$(binds)" -gt 0 ] || fail "a running guest's bind shows in its mountinfo"
  [ -z "$real" ] || cat /proc/[0-9]*/mountinfo 2>/dev/null | grep -F "$w/tmp/" | grep -q ' - proc ' || fail "a running guest's proc mount shows in its mountinfo, so nomount would see one left"
  case "$sig" in
    (TERM) kill -TERM "$pid" ;;
    (unshare) wp="$(ps -o pid= --ppid "$pid")"
      kill -KILL $(ps -o pid=,args= --ppid $wp | awk '$0 !~ / sleep 1$/ { print $1 }') ;;
    (zombie) env kill -KILL "$pid"; sleep 0.5
      [ "$(ps -o stat= -p "$pid" | cut -c1)" = Z ] || fail "the zombie case has no zombie"
      gone "a guest.sh left a zombie"; nomount "a guest.sh left a zombie"
      kill "$parent"; pid=$parent ;;
    (KILL) env kill -KILL -- "-$pid" ;;
  esac
  t0="$(date +%s)"
  rc=0; wait "$pid" || rc=$?
  gone "$sig"; nomount "$sig"
  [ $(($(date +%s) - t0)) -le 10 ] || fail "$sig took $(($(date +%s) - t0))s: the guest ran out its sleep"
  case "$sig" in (TERM) want=143 ;; (unshare) want=137 ;; (*) want= ;; esac
  if [ -n "$want" ]; then
    [ "$rc" = "$want" ] || fail "$sig exits $want, not $rc: $(cat "$w/err")"
    [ -z "$(ls "$w/tmp")" ] || fail "$sig leaves the guest's tree: $(ls "$w/tmp")"
  fi
done
[ -f "$w/ws/in" ] || fail "a killed run keeps the workspace"
if [ -n "$real" ]; then echo "ok: a killed run leaves no guest, no mount (namespaces for real)"; else echo "ok: a killed run leaves no guest (namespaces stood in for: $why)"; fi

printf 'echo hi\n' > "$w/s.sh"
expect "an older --version" 1 "cannot fetch https://example.invalid/old.tar.gz" run --os linux --arch riscv64 --version 24.04.4 --workspace "$w/ws" "$w/s.sh"
expect "no such --version" 64 "no linux riscv64 24.04.9" run --os linux --arch riscv64 --version 24.04.9 --workspace "$w/ws" "$w/s.sh"
printf 'tampered' > "$w/cache/$sha.tar.gz"
rm -f "$w/ws/out"
expect "a tampered image" 1 "cannot fetch" run --os linux --arch riscv64 --workspace "$w/ws" "$w/s.sh"
[ ! -e "$w/ws/out" ] || fail "nothing runs from an unverified image"
echo "ok: the image comes from the pin, verified"
