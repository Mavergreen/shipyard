#!/bin/sh
# platform: host-agnostic -- runs on Linux and macOS alike, since guest-vm.sh's BSD rows run on both
#   usage: guest-lib-test.sh
#          scripts/guest-lib.sh's host-facing helpers and scripts/lib/setsid.py: stat_of reads a process's
#          state and start time through ps (Z for a zombie, nothing once it is gone); setsid.py starts its
#          command in a session of its own, forking when it is a group leader, with its status; guest_accel
#          picks kvm, then hvf when the host's arch matches and qemu lists it, else tcg; guest_firmware and
#          guest_ovmf_vars find firmware in order, VARS by their table; guest_tar_flags keeps a bsdtar's
#          extended attributes out, and on macOS the real tar's archive carries none. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-lib-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fails=0
fail() { echo "FAIL: guest-lib: $*"; fails=$((fails + 1)); }
. "$S/guest-lib.sh"

# spec: scripts/guest-lib.sh "$guest_stat_of" -- run as the watcher runs it, sh -c with $p set
st() { sh -c "$guest_stat_of"'
p=$1; stat_of' st "$1"; }
sleep 30 & sp=$!
a="$(st "$sp")" || fail "stat_of found no living sleep"
set -f; set -- $a; set +f
[ $# -ge 2 ] && [ "$1" != Z ] || fail "stat_of of a living sleep: '$a'"
[ "$(st "$sp")" = "$a" ] || fail "stat_of changed for one process: '$a', then '$(st "$sp")'"
kill "$sp"; wait "$sp" 2> /dev/null || :
rc=0; st "$sp" > /dev/null || rc=$?
[ "$rc" -ne 0 ] || fail "stat_of found a process that is gone"
sh -c 'sleep 0 & echo $! > "$1"; exec sleep 3' zp "$w/zpid" & zp=$!
sleep 1
z="$(st "$(cat "$w/zpid")")" || fail "stat_of found no zombie"
[ "${z%% *}" = Z ] || fail "stat_of of a zombie: '$z'"
kill "$zp" 2> /dev/null || :; wait "$zp" 2> /dev/null || :
echo "ok: stat_of reads a process's state and start through ps, Z for a zombie, nothing once gone"

# spec: scripts/lib/setsid.py -- a session of its own, forking when a group leader
sid() { python3 -I -c 'import os; print(os.getsid(0))'; }
mine="$(sid)"
theirs="$(python3 -I "$S/lib/setsid.py" python3 -I -c 'import os; print(os.getsid(0))')"
[ -n "$theirs" ] && [ "$theirs" != "$mine" ] || fail "setsid.py did not start a session of its own ($mine, $theirs)"
rc=0; python3 -I "$S/lib/setsid.py" sh -c 'exit 7' || rc=$?
[ "$rc" -eq 7 ] || fail "setsid.py did not pass on its command's status: $rc"
rc=0; python3 -I "$S/lib/setsid.py" python3 -I "$S/lib/setsid.py" sh -c 'exit 5' || rc=$?
[ "$rc" -eq 5 ] || fail "setsid.py as a group leader did not fork and pass on the status: $rc"
rc=0; python3 -I "$S/lib/setsid.py" "$w/none" 2> /dev/null || rc=$?
[ "$rc" -eq 127 ] || fail "setsid.py with no such command: $rc"
echo "ok: setsid.py starts its command in a session of its own, forking as a group leader, with its status"

# spec: scripts/guest-lib.sh guest_accel -- uname and qemu stood in
mkdir "$w/bin"
cat > "$w/bin/uname" <<U
#!/bin/sh
case "\$1" in (-s) cat "$w/os" ;; (-m) cat "$w/m" ;; esac
U
printf '#!/bin/sh\n[ "$1 $2" = "-accel help" ] || exit 1\nprintf "Accelerators supported in QEMU binary:\\n"\ncat "%s/accels"\n' "$w" > "$w/bin/qemu"
chmod +x "$w/bin/uname" "$w/bin/qemu"
acc() {  # spec: $1 = host OS, $2 = host uname -m, $3 = accelerators qemu lists, $4 = guest arch, $5 = expected
  printf '%s\n' "$1" > "$w/os"; printf '%s\n' "$2" > "$w/m"; printf "$3" > "$w/accels"
  got="$(PATH="$w/bin:$PATH" guest_accel "$4" qemu)"
  [ "$got" = "$5" ] || fail "guest_accel on $1 $2 listing '$3' for $4: $got, wanted $5"
}
acc Darwin arm64 'hvf\ntcg\n' aarch64 hvf
acc Darwin arm64 'hvf\ntcg\n' x86_64 tcg
acc Darwin arm64 'tcg\n' aarch64 tcg
acc Darwin x86_64 'hvf\ntcg\n' x86_64 hvf
acc Darwin x86_64 'hvf\ntcg\n' aarch64 tcg
acc Linux aarch64 'tcg\n' x86_64 tcg
echo "ok: guest_accel picks hvf only for a guest of the host's arch that qemu lists it for, else tcg"

# spec: scripts/guest-lib.sh guest_firmware, guest_ovmf_vars
mkdir -p "$w/deb" "$w/pkgsrc"
[ "$(guest_ovmf_vars /opt/pkg/share/qemu/edk2-x86_64-code.fd)" = /opt/pkg/share/qemu/edk2-i386-vars.fd ] || fail "pkgsrc's x86_64 code takes edk2-i386-vars.fd"
[ "$(guest_ovmf_vars /usr/share/OVMF/OVMF_CODE_4M.fd)" = /usr/share/OVMF/OVMF_VARS_4M.fd ] || fail "Debian's OVMF_CODE_4M takes OVMF_VARS_4M"
rc=0; guest_ovmf_vars /x/QEMU_EFI.fd > /dev/null || rc=$?
[ "$rc" -ne 0 ] || fail "a file with no VARS twin maps to one"
: > "$w/pkgsrc/edk2-x86_64-code.fd"
list="$w/deb/OVMF_CODE_4M.fd $w/pkgsrc/edk2-x86_64-code.fd"
rc=0; guest_firmware "$list" vars > /dev/null || rc=$?
[ "$rc" -ne 0 ] || fail "a code file without its VARS file counts"
: > "$w/pkgsrc/edk2-i386-vars.fd"
[ "$(guest_firmware "$list" vars)" = "$w/pkgsrc/edk2-x86_64-code.fd" ] || fail "pkgsrc's pair is not found when Debian's is absent"
: > "$w/deb/OVMF_CODE_4M.fd"; : > "$w/deb/OVMF_VARS_4M.fd"
[ "$(guest_firmware "$list" vars)" = "$w/deb/OVMF_CODE_4M.fd" ] || fail "Debian's pair is not found first"
: > "$w/pkgsrc/edk2-aarch64-code.fd"
[ "$(guest_firmware "$w/deb/QEMU_EFI.fd $w/pkgsrc/edk2-aarch64-code.fd")" = "$w/pkgsrc/edk2-aarch64-code.fd" ] || fail "the aarch64 list does not fall to pkgsrc's"
case " $guest_efi_aarch64 " in (*" /usr/share/AAVMF/AAVMF_CODE.fd /opt/pkg/share/qemu/edk2-aarch64-code.fd "*) ;; (*) fail "pkgsrc's aarch64 firmware is not searched after Debian's: $guest_efi_aarch64" ;; esac
case " $guest_ovmf_x86_64 " in (*" /usr/share/OVMF/OVMF_CODE_4M.fd /opt/pkg/share/qemu/edk2-x86_64-code.fd "*) ;; (*) fail "pkgsrc's OVMF is not searched after Debian's: $guest_ovmf_x86_64" ;; esac
echo "ok: firmware is found in order, Debian's then pkgsrc's, and a VARS file by the table"

# spec: scripts/guest-lib.sh guest_tar_flags
printf '#!/bin/sh\necho "bsdtar 3.7.4 - libarchive 3.7.4"\n' > "$w/bin/tar"; chmod +x "$w/bin/tar"
[ "$(PATH="$w/bin:$PATH" guest_tar_flags)" = "--no-xattrs --no-mac-metadata" ] || fail "a bsdtar gets no flags to keep its attributes out"
printf '#!/bin/sh\necho "bsdtar 2.8.3 - libarchive 2.8.3"\n' > "$w/bin/tar"
[ "$(PATH="$w/bin:$PATH" guest_tar_flags)" = "--disable-copyfile" ] || fail "10.9's bsdtar gets flags it refuses"
printf '#!/bin/sh\necho "tar (GNU tar) 1.35"\n' > "$w/bin/tar"
[ -z "$(PATH="$w/bin:$PATH" guest_tar_flags)" ] || fail "GNU tar gets bsdtar's flags"
if [ "$(uname -s)" = Darwin ]; then
  mkdir "$w/ws"; printf 'x\n' > "$w/ws/f"; xattr -w com.example.guest-lib-test yes "$w/ws/f"
  # shellcheck disable=SC2046
  tar $(guest_tar_flags) -C "$w/ws" -cf "$w/with.tar" .
  tar -C "$w/ws" -cf "$w/bare.tar" .
  grep -q 'com.example.guest-lib-test' "$w/bare.tar" || fail "this Mac's tar packs no attribute without the flags, so the test proves nothing"
  ! grep -q 'com.example.guest-lib-test' "$w/with.tar" || fail "this Mac's tar packed an extended attribute with guest_tar_flags"
  echo "ok: on this Mac the workspace's tar carries no extended attribute"
fi
echo "ok: guest_tar_flags keeps a bsdtar's attributes and Mac metadata out, and leaves another tar alone"
[ "$fails" -eq 0 ] || { echo "FAIL: $fails case(s) in guest-lib"; exit 1; }
echo "PASS: guest-lib"
