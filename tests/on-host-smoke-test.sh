#!/bin/sh
# platform: host-agnostic -- it runs a host archive on the host it is for, so off Linux (a Mac) it skips; every
#   OS's library check is proven in each guest by tests/guest/on-host-smoke.sh
# spec: scripts/on-host-smoke.sh -- refuses an archive for another host, one its sums do not list or vouch for,
#       and a prefix that exists outside a guest or CI; replaces one inside; fails a program whose libraries do
#       not resolve and a command that fails; removes what it unpacked.
set -eu
unset GUEST_OS CI 2> /dev/null || :
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/on-host-smoke.sh"
[ "$(uname -s)" = Linux ] || { echo "SKIP: on-host-smoke.sh runs a Linux archive here; $(uname -s) is not Linux"; exit 77; }
. "$here/../scripts/lib/host-archive.sh"
. "$here/lib/elf-fixture.sh"
case "$(uname -m)" in x86_64) A=x86_64 ;; aarch64) A=arm64 ;; riscv64) A=riscv64 ;; *) echo "SKIP: no archive arch for $(uname -m)"; exit 77 ;; esac
w="$(mktemp -d "${TMPDIR:-/tmp}/on-host-smoke-test.XXXXXX")"   # template: 10.9 BSD mktemp requires one
trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
sums() { (cd "$w/dist" && for f in *.tar.gz; do printf '%s  %s\n' "$(sha256sum "$f" | cut -d' ' -f1)" "$f"; done) > "$w/dist/SHA256SUMS"; }
pack() {  # $1 = archive name, then files to lay down as SRC:DEST under opt/mavergreen/fleet
  _n="$1"; shift; rm -rf "$w/t"; mkdir -p "$w/t/opt/mavergreen/fleet/bin"
  for _p in "$@"; do mkdir -p "$(dirname "$w/t/opt/mavergreen/fleet/${_p#*:}")"; cp "${_p%%:*}" "$w/t/opt/mavergreen/fleet/${_p#*:}"; done
  mkdir -p "$w/dist"; (cd "$w/t" && tar -czf "$w/dist/$_n" opt)
}
run() { rc=0; out="$(ON_HOST_SMOKE_ROOT="$w/root" sh "$S" "$@" 2>&1)" || rc=$?; }
TRUE="$(command -v true)"; case "$TRUE" in /*) ;; *) TRUE=/bin/true ;; esac
G="fleet-1.0.0-linux-$A.tar.gz"
pack "$G" "$TRUE:bin/true"; sums

run --sums "$w/dist/SHA256SUMS" "$w/dist/$G"
[ "$rc" -eq 64 ] || fail "no command is a usage error: $rc $out"
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- "$w/root/opt/mavergreen/fleet/bin/true"
[ "$rc" -eq 0 ] || fail "a Linux archive of the host's own program runs here: $out"
printf '%s\n' "$out" | grep -qF "on-host-smoke: 1 dynamic programs resolve their libraries" || fail "the program is checked: $out"
[ ! -e "$w/root/opt/mavergreen/fleet" ] || fail "outside a guest or CI, what it unpacked is removed"
echo "ok: on-host-smoke.sh unpacks a host archive at /opt/mavergreen/SHORT, checks it and runs it"

mkdir -p "$w/root/opt/mavergreen/fleet"; : > "$w/root/opt/mavergreen/fleet/mine"
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "opt/mavergreen/fleet exists" || fail "outside a guest or CI an existing prefix is refused: $rc $out"
[ -f "$w/root/opt/mavergreen/fleet/mine" ] || fail "a refused run leaves the existing prefix alone"
rc=0; out="$(GUEST_OS=linux ON_HOST_SMOKE_ROOT="$w/root" sh "$S" --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- test ! -e "$w/root/opt/mavergreen/fleet/mine" 2>&1)" || rc=$?
[ "$rc" -eq 0 ] || fail "in a guest an existing prefix is replaced: $out"
rm -rf "$w/root"
echo "ok: on-host-smoke.sh replaces /opt/mavergreen/SHORT only in a guest or CI"

O="fleet-1.0.0-freebsd-$A.tar.gz"; pack "$O" "$TRUE:bin/true"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$O" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "is for freebsd-$A, and this host is linux-$A" || fail "another OS's archive is refused: $rc $out"
cp "$w/dist/$G" "$w/dist/fleet-2.0.0-linux-$A.tar.gz"
run --sums "$w/dist/SHA256SUMS" "$w/dist/fleet-2.0.0-linux-$A.tar.gz" -- true
rm -f "$w/dist/fleet-2.0.0-linux-$A.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "does not list fleet-2.0.0-linux-$A.tar.gz" || fail "an archive the sums do not list is refused: $rc $out"
sums; printf 'x' >> "$w/dist/$G"
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "$G has SHA-256" || fail "an archive whose bytes changed is refused: $rc $out"
echo "ok: on-host-smoke.sh refuses an archive for another host, or one its sums do not vouch for"

# spec: scripts/on-host-smoke.sh -- measured: glibc's ld.so --list exits 127 when a library is missing.
#       The host's own true with its libc.so.6 renamed (same length) needs a library nothing has.
cp "$TRUE" "$w/needs"
off="$(grep -abo 'libc\.so\.6' "$w/needs" | head -1 | cut -d: -f1)"
[ -n "$off" ] || fail "the host's true names libc.so.6"
printf 'X' | dd of="$w/needs" bs=1 seek=$((off + 3)) conv=notrunc 2> /dev/null
pack "$G" "$TRUE:bin/true" "$w/needs:bin/needs"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "bin/needs does not resolve its libraries on linux-$A" || fail "a program whose library is missing fails: $rc $out"
pack "$G" "$TRUE:bin/true"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- false
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "false exited 1" || fail "a command that fails, fails: $rc $out"
[ ! -e "$w/root/opt/mavergreen/fleet" ] || fail "a failed run removes what it unpacked"
echo "ok: on-host-smoke.sh fails a program whose libraries do not resolve, and a command that fails"

case "$A" in x86_64) M=62 ;; arm64) M=183 ;; riscv64) M=243 ;; esac
shipyard_test_elf64 "$w/fx/lostinterp" 0 3 "$M" /lib64/ld-linux-gone.so.2 -
pack "$G" "$TRUE:bin/true" "$w/fx/lostinterp:bin/lostinterp"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "bin/lostinterp needs the interpreter /lib64/ld-linux-gone.so.2, which this host lacks" \
  || fail "a program whose interpreter this host lacks fails: $rc $out"
shipyard_test_elf64 "$w/fx/static" 0 2 "$M" - -
pack "$G" "$TRUE:bin/true" "$w/fx/static:bin/static"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -qF "on-host-smoke: bin/static is static" || fail "a static Linux program passes: $rc $out"
shipyard_test_elf64 "$w/fx/addon" 0 3 "$M" - - 1
pack "$G" "$TRUE:bin/true" "$w/fx/addon:libexec/x.node"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "libexec/x.node does not resolve its libraries" \
  || fail "a shared object with no interpreter that needs a library, named other than .so, is checked: $rc $out"
shipyard_test_elf64 "$w/fx/spie" 0 3 "$M" - -
pack "$G" "$TRUE:bin/true" "$w/fx/spie:libexec/spie"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -qF "on-host-smoke: libexec/spie is static" || fail "a static PIE (DYN, no interpreter, nothing needed) passes: $rc $out"
echo "ok: on-host-smoke.sh fails a missing interpreter, passes a static program, and checks a .node addon"

B="Fleet-1.0.0-linux-$A.tar.gz"
pack "$B" "$TRUE:bin/true"; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$B" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "on-host-smoke: $B: " || fail "a short the convention refuses is refused before anything unpacks: $rc $out"
[ ! -e "$w/root/opt/mavergreen/Fleet" ] || fail "a refused short unpacks nothing"
echo "ok: on-host-smoke.sh refuses a short the convention refuses"
