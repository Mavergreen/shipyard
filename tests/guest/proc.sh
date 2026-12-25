#!/bin/sh
# platform: host-agnostic -- run inside each of shipyard's Linux guest rows (scripts/guest.sh), as root, with the
#   guest action's `packages: patchelf`, from a workspace where the caller left the words host-marker running
# spec: scripts/guest.sh "a /proc of its own" -- a program finds its libraries through a $ORIGIN RUNPATH when it is
#       run, as on any Linux host (glibc takes a main program's $ORIGIN from /proc/self/exe; llvm22's PR #6 failed
#       without it, 2026-12-25); /proc shows the guest's processes alone, and /proc/sys cannot be written.
set -eu
[ "${GUEST_OS:-}" = linux ] || { echo "proc (guest): run me in a Linux guest (scripts/guest.sh)" >&2; exit 64; }
fail() { echo "FAIL ($GUEST_OS $GUEST_ARCH): $1" >&2; exit 1; }
w="$(mktemp -d /tmp/proc-guest.XXXXXX)"; trap 'rm -rf "$w"' EXIT
mkdir "$w/bin" "$w/lib"
z="$(ls /usr/lib/*-linux-gnu/libz.so.1 /lib/*-linux-gnu/libz.so.1 2> /dev/null | head -1)"
[ -n "$z" ] || fail "ubuntu-base has no libz.so.1 to stand in for a library"
cp "$z" "$w/lib/libbeside.so.1"
# platform: Ubuntu 26.04's coreutils are one multi-call program; readlink is copied, not linked, so its name still says which
cp -L "$(command -v readlink)" "$w/bin/readlink"
patchelf --set-rpath '$ORIGIN/../lib' --add-needed libbeside.so.1 "$w/bin/readlink"
rc=0; exe="$("$w/bin/readlink" /proc/self/exe 2>&1)" || rc=$?
[ "$rc" -eq 0 ] || fail "a program with a \$ORIGIN RUNPATH to a library beside it runs: $rc $exe"
[ "$exe" = "$w/bin/readlink" ] || fail "/proc/self/exe names the program, not '$exe'"
echo "ok ($GUEST_OS $GUEST_ARCH): a program with a \$ORIGIN RUNPATH finds its library, and /proc/self/exe names it"
read -r p _ < /proc/self/stat
[ "$p" = "$$" ] || fail "/proc is not the guest's own pid namespace's: it calls $$ $p"
! cat /proc/[0-9]*/cmdline | tr '\000' ' ' | grep -q 'host-marke[r]' || fail "/proc shows a host process"
echo "ok ($GUEST_OS $GUEST_ARCH): /proc shows only the guest's own processes"
v="$(cat /proc/sys/vm/swappiness)"
if (echo "$v" > /proc/sys/vm/swappiness) 2> /dev/null; then fail "/proc/sys can be written"; fi
echo "ok ($GUEST_OS $GUEST_ARCH): /proc/sys cannot be written"
