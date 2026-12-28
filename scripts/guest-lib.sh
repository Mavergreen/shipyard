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
#          guest_freebsd_pinned_mirrors adds a last resort only when the caller already has a digest.
#          guest_netbsd_path VERSION ARCH prints a NetBSD image's path under a release root: amd64's live
#          image (NetBSD-V/images/NetBSD-V-amd64-live.img.gz, an installed system), arm64's gzimg
#          (NetBSD-V/evbarm-aarch64/binary/gzimg/arm64.img.gz); it refuses VERSION and ARCH as the freebsd
#          one does. guest_netbsd_mirrors prints the release roots: GUEST_NETBSD_MIRRORS when set, else
#          cdn.netbsd.org, then archive.netbsd.org's NetBSD-archive, where a release moves.
#          guest_netbsd_pinned_mirrors adds a last resort for images with a known digest.
#          guest_openbsd_path VERSION ARCH prints an OpenBSD install image's path under a release root
#          (V/ARCH/installVV.img, VV the version without its dot), refusing VERSION and ARCH as the
#          others do; guest_openbsd_mirrors prints GUEST_OPENBSD_MIRRORS when set, else cdn.openbsd.org.
#          guest_accel GUESTARCH QEMU prints the accelerator for a guest of that arch (x86_64 or aarch64, as
#          uname -m spells it): kvm on Linux when the host is that arch and /dev/kvm is read-write for you;
#          else hvf when the host is that arch and QEMU -accel help lists it; else tcg.
#          guest_firmware LIST [vars] prints the first file of LIST (space-separated) that exists; with vars,
#          only one whose VARS file guest_ovmf_vars names and that exists too. guest_ovmf_vars CODE prints the
#          VARS file beside an OVMF code file, by a table: edk2-x86_64-code.fd to edk2-i386-vars.fd (pkgsrc's
#          names), else CODE to VARS in the name (OVMF_CODE_4M.fd to OVMF_VARS_4M.fd), or returns 1. $guest_efi_aarch64 and $guest_ovmf_x86_64 are the firmware
#          searched, Debian's paths first, then pkgsrc's (/opt/pkg/share/qemu).
#          guest_tar_flags prints the flags that keep a bsdtar (macOS's tar) from packing extended
#          attributes and Mac metadata, which a guest's tar cannot restore, and nothing for another tar.
#          $guest_stat_of defines stat_of, which prints the state and start time of process $p (Z for a
#          zombie) through ps, or returns 1 when it is gone.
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
guest_freebsd_pinned_mirrors() {
  guest_freebsd_mirrors
  # spec: never let a third-party mirror supply new pins to guest-pin-fill.sh.
  if [ -z "${GUEST_FREEBSD_MIRRORS:-}" ]; then
    printf '%s\n' https://ftpmirror.your.org/pub/FreeBSD-Archive/old-releases/VM-IMAGES
  fi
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
# spec: https://www.netbsd.org/mirrors/ lists JAIST for pkgsrc. Package
#       downloads have no image pin, so changing host requires explicit opt-in.
guest_netbsd_pkgsrc_host() {
  case "${GUEST_NETBSD_PKGSRC_HOST:-cdn.netbsd.org}" in
    (cdn.netbsd.org) echo cdn.netbsd.org ;;
    (ftp.jaist.ac.jp) echo ftp.jaist.ac.jp ;;
    (*) return 1 ;;
  esac
}
guest_netbsd_pinned_mirrors() {
  guest_netbsd_mirrors
  if [ -z "${GUEST_NETBSD_MIRRORS:-}" ]; then
    printf '%s\n' https://ftp.fau.de/netbsd
  fi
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
#           INT or TERM, and once guest.sh ($1) is gone: ps says its state is Z, or its start time is not the
#           one it had, since root's kill -0 succeeds on a zombie; the trap is set before the fork and kills $!
#           until $u is set. ps, not /proc, so it runs on macOS too; lstart is to the second, so a pid reused
#           within the second it died in is missed, and the run's own trap still cleans up
guest_stat_of="$(cat <<'W'
stat_of() {
  s="$(ps -o stat= -o lstart= -p "$p" 2>/dev/null)" || return 1
  set -f; set -- $s; set +f
  [ $# -ge 2 ] || return 1
  z=$1; shift
  case "$z" in (Z*) z=Z ;; esac
  echo "$z $*"
}
W
)"
guest_watch="$guest_stat_of
$(cat <<'W'
p=$1; shift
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
guest_accel() {
  _m="$(uname -m)"; [ "$_m" != arm64 ] || _m=aarch64
  if [ "$_m" = "$1" ]; then
    if [ "$(uname -s)" = Linux ] && [ -r /dev/kvm ] && [ -w /dev/kvm ]; then echo kvm; return 0; fi
    if "$2" -accel help 2> /dev/null | grep -qx hvf; then echo hvf; return 0; fi
  fi
  echo tcg
}
guest_efi_aarch64="/usr/share/qemu-efi-aarch64/QEMU_EFI.fd /usr/share/AAVMF/AAVMF_CODE.fd /opt/pkg/share/qemu/edk2-aarch64-code.fd"
guest_ovmf_x86_64="/usr/share/OVMF/OVMF_CODE_4M.fd /opt/pkg/share/qemu/edk2-x86_64-code.fd"
guest_ovmf_vars() {
  _d="$(dirname "$1")" _b="$(basename "$1")"
  case "$_b" in
    (edk2-x86_64-code.fd) echo "$_d/edk2-i386-vars.fd" ;;
    (*CODE*) echo "$_d/$(printf '%s' "$_b" | sed 's/CODE/VARS/')" ;;
    (*) return 1 ;;
  esac
}
guest_firmware() {
  for _f in $1; do
    [ -f "$_f" ] || continue
    if [ "${2:-}" = vars ]; then _v="$(guest_ovmf_vars "$_f")" && [ -f "$_v" ] || continue; fi
    echo "$_f"; return 0
  done
  return 1
}
guest_tar_flags() {
  # spec: https://man.freebsd.org/cgi/man.cgi?query=bsdtar -- --no-xattrs and --no-mac-metadata; macOS's tar
  #       otherwise packs com.apple.provenance, which FreeBSD's tar cannot restore (2026-12-24)
  # platform: 10.9's tar (bsdtar 2.8.3) refuses both and spells the second --disable-copyfile (2026-12-26)
  case "$(tar --version 2> /dev/null)" in
    (*"bsdtar 2."*) echo "--disable-copyfile" ;;
    (*bsdtar*) echo "--no-xattrs --no-mac-metadata" ;;
  esac
}
