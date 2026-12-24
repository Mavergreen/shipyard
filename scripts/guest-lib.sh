#!/bin/sh
# platform: host-agnostic
#   usage: . guest-lib.sh
#          Sourced helpers guest.sh, guest-vm.sh and guest-pin-fill.sh share. SOURCE it, don't execute it.
#          guest_pin_row PIN OS ARCH [VERSION] prints PIN's line for OS ARCH (at VERSION; with none, the
#          last), or nothing. guest_freebsd_path VERSION ARCH prints a FreeBSD VM image's path under a
#          VM-IMAGES root (VERSION-RELEASE/<dir>/Latest/<file>, the BASIC-CLOUDINIT UFS qcow2.xz), and
#          returns 1 for a VERSION that is not MAJOR.MINOR in digits, which goes into a URL and a sed, or
#          an arch FreeBSD publishes none for here (amd64 and arm64 only).
#          guest_freebsd_mirrors prints the VM-IMAGES roots to try in order, one a line: GUEST_FREEBSD_MIRRORS
#          (space-separated) when set, else download.freebsd.org's releases, then archive.freebsd.org's
#          old-releases, where a release moves when it leaves the first.
#          guest_netbsd_path VERSION ARCH prints a NetBSD image's path under a release root: amd64's live
#          image (NetBSD-V/images/NetBSD-V-amd64-live.img.gz, an installed system), arm64's gzimg
#          (NetBSD-V/evbarm-aarch64/binary/gzimg/arm64.img.gz); it refuses VERSION and ARCH as the freebsd
#          one does. guest_netbsd_mirrors prints the release roots: GUEST_NETBSD_MIRRORS when set, else
#          cdn.netbsd.org, then archive.netbsd.org's NetBSD-archive, where a release moves.
#          guest_openbsd_path VERSION ARCH prints an OpenBSD install image's path under a release root
#          (V/ARCH/installVV.img, VV the version without its dot), refusing VERSION and ARCH as the
#          others do; guest_openbsd_mirrors prints GUEST_OPENBSD_MIRRORS when set, else cdn.openbsd.org.
#          $guest_watch is the watcher: sh -c "$guest_watch" NAME PID CMD... runs CMD, and KILLs it on HUP,
#          INT or TERM, and once PID is gone; with GUEST_WATCH_RM set (paths, one a line), it then removes
#          them, but only when PID is gone, since a living PID cleans up itself. With CMD a long sleep, it
#          is a reaper alone.
# spec: tests/guest-test.sh
guest_pin_row() {
  awk -v o="$2" -v a="$3" -v v="${4:-}" '$1 == o && $2 == a && (v == "" || $3 == v)' "$1" | tail -1
}
guest_freebsd_path() {
  case "$1" in (''|*[!0-9.]*|.*|*.|*.*.*) return 1 ;; (*.*) ;; (*) return 1 ;; esac
  case "$2" in
    (amd64) printf '%s-RELEASE/amd64/Latest/FreeBSD-%s-RELEASE-amd64-BASIC-CLOUDINIT-ufs.qcow2.xz\n' "$1" "$1" ;;
    (arm64) printf '%s-RELEASE/aarch64/Latest/FreeBSD-%s-RELEASE-arm64-aarch64-BASIC-CLOUDINIT-ufs.qcow2.xz\n' "$1" "$1" ;;
    (*) return 1 ;;
  esac
}
guest_netbsd_path() {
  case "$1" in (''|*[!0-9.]*|.*|*.|*.*.*) return 1 ;; (*.*) ;; (*) return 1 ;; esac
  case "$2" in
    (amd64) printf 'NetBSD-%s/images/NetBSD-%s-amd64-live.img.gz\n' "$1" "$1" ;;
    (arm64) printf 'NetBSD-%s/evbarm-aarch64/binary/gzimg/arm64.img.gz\n' "$1" ;;
    (*) return 1 ;;
  esac
}
guest_netbsd_mirrors() {
  # spec: https://archive.netbsd.org/pub/NetBSD-archive/ -- a release cdn.netbsd.org drops is kept there,
  #       path for path (10.1 and 11.0, measured 2026-12-23)
  printf '%s\n' ${GUEST_NETBSD_MIRRORS:-https://cdn.netbsd.org/pub/NetBSD https://archive.netbsd.org/pub/NetBSD-archive}
}
guest_openbsd_path() {
  case "$1" in (''|*[!0-9.]*|.*|*.|*.*.*) return 1 ;; (*.*) ;; (*) return 1 ;; esac
  case "$2" in (amd64|arm64) printf '%s/%s/install%s%s.img\n' "$1" "$2" "${1%.*}" "${1#*.}" ;; (*) return 1 ;; esac
}
guest_openbsd_mirrors() {
  # spec: https://cdn.openbsd.org/pub/OpenBSD/ -- the cdn keeps the last four releases (7.7 to 8.0 on
  #       2026-12-23) and OpenBSD keeps no archive of its own, so a pin older than that needs a mirror named
  printf '%s\n' ${GUEST_OPENBSD_MIRRORS:-https://cdn.openbsd.org/pub/OpenBSD}
}
guest_freebsd_mirrors() {
  # spec: https://www.freebsd.org/releases/ -- a release that reaches end of life leaves download.freebsd.org
  #       for archive.freebsd.org's old-releases, path for path; ftp-archive.freebsd.org's TLS names only
  #       archive.freebsd.org (measured 2026-12-23), so that name is the one fetched
  printf '%s\n' ${GUEST_FREEBSD_MIRRORS:-https://download.freebsd.org/releases/VM-IMAGES https://archive.freebsd.org/old-releases/VM-IMAGES}
}
# platform: sudo runs its command in a session of its own and unshare --fork does not end its child on
#           TERM (GHA ubuntu-24.04, measured 2026-12-23), so neither a signal to guest.sh's process group
#           nor one relayed through sudo reaches the guest; nor does SIGKILL to guest.sh reach a qemu it
#           started, and noble's qemu 8.2 has no exit-with-parent. This watcher KILLs its command on HUP,
#           INT or TERM, and once guest.sh ($1) is gone: its /proc stat says Z, or its start time (field
#           22, proc(5)) is not the one it had, since root's kill -0 succeeds on a zombie; the trap is set
#           before the fork and kills $! until $u is set
guest_watch="$(cat <<'W'
p=$1; shift
stat_of() { s="$(cat "/proc/$p/stat" 2>/dev/null)" || return 1; s="${s##*) }"; set -f; set -- $s; set +f; echo "$1 ${20}"; }
st="$(stat_of)" || exit 70
st="${st#* }"
alive() { now="$(stat_of)" || return 1; [ "${now%% *}" != Z ] && [ "${now#* }" = "$st" ]; }
u=
# spec: tests/guest-test.sh -- trap before the fork: a TERM between the fork and the trap would orphan the command
trap 't="${u:-$!}"; [ -z "$t" ] || { kill -KILL "$t" 2>/dev/null; wait "$t" 2>/dev/null; }; exit 143' HUP INT TERM
"$@" &
u=$!
gone=
while kill -0 "$u" 2>/dev/null; do
  alive || { gone=1; kill -KILL "$u" 2>/dev/null; break; }
  sleep 1 &
  wait $!
done
rc=0; wait "$u" || rc=$?
if [ -n "$gone" ]; then
  while IFS= read -r d; do [ -z "$d" ] || rm -rf "$d"; done <<R
${GUEST_WATCH_RM:-}
R
fi
exit "$rc"
W
)"
