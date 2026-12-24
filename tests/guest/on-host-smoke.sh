#!/bin/sh
# platform: host-agnostic -- run inside each of shipyard's guest rows (scripts/guest.sh), as root, from the
#   workspace: linux x86_64, arm64 and riscv64 (ubuntu-base, no compiler), freebsd, netbsd and openbsd (cc)
# spec: scripts/on-host-smoke.sh -- on the real OS, each way it checks a program's libraries passes a program
#       whose libraries resolve and fails one whose library is missing, executable and shared object alike, and
#       a static program passes.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../../scripts/on-host-smoke.sh"
[ -n "${GUEST_OS:-}" ] || { echo "on-host-smoke (guest): run me in a guest (scripts/guest.sh)" >&2; exit 64; }
fail() { echo "FAIL ($GUEST_OS $GUEST_ARCH): $1" >&2; exit 1; }
os="$(uname -s | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz')"
case "$GUEST_ARCH" in amd64|x86_64) A=x86_64 ;; *) A="$GUEST_ARCH" ;; esac
w="$(mktemp -d /tmp/on-host-smoke-guest.XXXXXX)"
trap 'rm -rf "$w"' EXIT
sha() { if command -v sha256sum > /dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  elif command -v sha256 > /dev/null 2>&1; then sha256 -q "$1"; else openssl dgst -sha256 "$1" | awk '{ print $NF }'; fi; }
N="fleet-1.0.0-$os-$A.tar.gz"
pack() {  # SRC:DEST... under opt/mavergreen/fleet, as $N, with its sums
  rm -rf "$w/t" "$w/dist"; mkdir -p "$w/t/opt/mavergreen/fleet/bin" "$w/dist"
  for _p in "$@"; do mkdir -p "$(dirname "$w/t/opt/mavergreen/fleet/${_p#*:}")"; cp "${_p%%:*}" "$w/t/opt/mavergreen/fleet/${_p#*:}"; done
  (cd "$w/t" && tar -czf "$w/dist/$N" opt) || return 1
  printf '%s  %s\n' "$(sha "$w/dist/$N")" "$N" > "$w/dist/SHA256SUMS"
}
smoke() { rc=0; out="$(sh "$S" --sums "$w/dist/SHA256SUMS" "$w/dist/$N" -- "$@" 2>&1)" || rc=$?; }
breaks() {  # FILE: rename the first libc NEEDED string in place, so the library it names exists nowhere
  _o="$(grep -abo 'libc\.so\.[0-9]' "$1" | head -1 | cut -d: -f1)"
  [ -n "$_o" ] || fail "$1 names no libc.so"
  printf 'X' | dd of="$1" bs=1 seek=$((_o + 3)) conv=notrunc 2> /dev/null
}

if [ "$os" = linux ]; then
  t=/usr/bin/true; [ -f "$t" ] || t=/bin/true
  cp "$t" "$w/good"
  z="$(ls /usr/lib/*-linux-gnu/libz.so.1 /lib/*-linux-gnu/libz.so.1 2> /dev/null | head -1)"
  [ -n "$z" ] || fail "ubuntu-base has no libz.so.1 to stand in for a shared object"
  cp "$z" "$w/libgood.so"
  cp "$w/good" "$w/needs"; breaks "$w/needs"
  cp "$w/libgood.so" "$w/libneeds.so"; breaks "$w/libneeds.so"
  cp "$w/libgood.so" "$w/addon.node"
else
  printf '#include <stdio.h>\nint main(void) { puts("ran"); return 0; }\n' > "$w/hello.c"
  printf 'int m348(void) { return 0; }\n' > "$w/lib.c"
  printf 'int m348(void);\nint main(void) { return m348(); }\n' > "$w/main.c"
  (cd "$w" && cc -o good hello.c && cc -static -o static hello.c && cc -shared -fPIC -o libgood.so lib.c \
    && cc -shared -fPIC -o libm348.so lib.c && cc -o needs main.c -L. -lm348 && cc -shared -fPIC -o libneeds.so main.c -L. -lm348 \
    && rm libm348.so) || fail "cc cannot build the probes"
  # platform: OpenBSD's cc -shared names no libc in a library that calls none (measured on 8.0), so the addon
  #           calls puts and names libc itself, and so has a library to resolve on every BSD
  printf '#include <stdio.h>\nint m348_addon(void) { return puts("addon"); }\n' > "$w/addon.c"
  (cd "$w" && cc -shared -fPIC -o addon.node addon.c -lc) || fail "cc cannot build the addon"
fi

pack "$w/good:bin/good" "$w/libgood.so:lib/libgood.so"
smoke /opt/mavergreen/fleet/bin/good
[ "$rc" -eq 0 ] || fail "an archive whose programs resolve runs: $out"
echo "ok ($os-$A): a program and a shared object whose libraries resolve pass"
if [ -f "$w/static" ]; then
  pack "$w/static:bin/static"
  smoke /opt/mavergreen/fleet/bin/static
  [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -qF "bin/static is static" || fail "a static program passes: $out"
  echo "ok ($os-$A): a static program passes"
fi
pack "$w/good:bin/good" "$w/needs:bin/needs"
smoke true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "bin/needs does not resolve its libraries on $os-$A" || fail "a program missing a library fails: $rc $out"
echo "ok ($os-$A): a program whose library is missing fails"
pack "$w/good:bin/good" "$w/libneeds.so:lib/libneeds.so"
smoke true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "lib/libneeds.so does not resolve its libraries on $os-$A" || fail "a shared object missing a library fails: $rc $out"
echo "ok ($os-$A): a shared object whose library is missing fails"
pack "$w/good:bin/good" "$w/addon.node:libexec/x.node"
smoke true
[ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -qF "2 dynamic programs resolve their libraries" || fail "a .node addon is checked as a shared object, and passes: $rc $out"
pack "$w/good:bin/good" "$w/libneeds.so:libexec/x.node"
smoke true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "libexec/x.node does not resolve its libraries on $os-$A" || fail "a .node addon missing a library fails: $rc $out"
echo "ok ($os-$A): a shared object named other than .so is checked"
case "$os" in
  netbsd|freebsd)
    # spec: scripts/on-host-smoke.sh -- the dlopen probe's failure to build is said, not swallowed with the
    #       probe's own output; PATH holds every tool of the base system but cc
    mkdir "$w/nocc"
    for d in /bin /sbin /usr/bin /usr/sbin; do
      for t in "$d"/*; do
        n="${t##*/}"; [ "$n" = cc ] || [ -e "$w/nocc/$n" ] || ln -s "$t" "$w/nocc/$n"
      done
    done
    pack "$w/good:bin/good" "$w/libgood.so:lib/libgood.so"
    rc=0; out="$(PATH="$w/nocc" sh "$S" --sums "$w/dist/SHA256SUMS" "$w/dist/$N" -- true 2>&1)" || rc=$?
    [ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "this host has no cc to build the dlopen probe" || fail "no cc is said: $rc $out"
    echo "ok ($os-$A): a host with no cc says so" ;;
esac
