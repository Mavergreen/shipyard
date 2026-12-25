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

# spec: scripts/on-host-smoke.sh step 3a (QUEUE 377) -- an archive's requires, and theirs, are laid down beside
#       it, fetched and verified as fetch_product_tar.sh does, before its programs are checked; a require that
#       cannot be fetched, verified or met fails the smoke. Releases are served from file:// (MAVERGREEN_RELEASES)
#       and the products from a registry of the test's own (MAVERGREEN_PRODUCT_NAMES).
plist() {  # $1 = file, $2 = short, $3 = version, then requires
  _f="$1"; _s="$2"; _v="$3"; shift 3
  { printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0">' '<dict>'
    printf '  <key>product</key>\n  <string>%s</string>\n  <key>version</key>\n  <string>%s</string>\n' "$_s" "$_v"
    if [ $# -gt 0 ]; then
      printf '  <key>requires</key>\n  <array>\n'
      for _r in "$@"; do printf '    <string>%s</string>\n' "$(printf '%s' "$_r" | sed 's/>/\&gt;/g')"; done
      printf '  </array>\n'
    fi
    printf '%s\n' '</dict>' '</plist>'; } > "$_f"
}
rm -rf "$w/t"; mkdir -p "$w/t/opt/mavergreen/fleet/bin"; cp "$TRUE" "$w/t/opt/mavergreen/fleet/bin/true"
plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
rc=0; out="$(STEVEDORE= STEVEDORE_RELEASES="file://$w/no-stevedore" STEVEDORE_CACHE="$w/sc" ON_HOST_SMOKE_ROOT="$w/root" \
  sh "$S" --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true 2>&1)" || rc=$?
[ "$rc" -eq 0 ] || fail "an archive whose mavergreen.plist requires nothing needs no stevedore: $rc $out"
[ ! -e "$w/sc" ] || fail "an archive whose mavergreen.plist requires nothing fetches nothing"
echo "ok: on-host-smoke.sh lays down nothing, and fetches nothing, for an archive that requires nothing"
if [ "$A" != x86_64 ]; then
  plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 dep
  (cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
  run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
  [ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "lays requires down only on linux-x86_64" || fail "requires on a host stevedore does not serve fail by name: $rc $out"
  echo "ok: on-host-smoke.sh names the hosts it can lay requires down on"; exit 0
fi
export STEVEDORE="${STEVEDORE:-$(sh "$here/../scripts/fetch_stevedore.sh")}" || fail "fetch_stevedore.sh failed"
release() {  # $1 = short, $2 = version, then requires: publish SHORT-VERSION-linux-A.tar.gz under $w/rel
  _s="$1"; _v="$2"; shift 2; _d="$w/rel/Mavergreen/$_s-repo/releases"
  rm -rf "$w/r"; mkdir -p "$w/r/opt/mavergreen/$_s/bin" "$_d/download/$_v"
  cp "$TRUE" "$w/r/opt/mavergreen/$_s/bin/true"; plist "$w/r/opt/mavergreen/$_s/mavergreen.plist" "$_s" "$_v" "$@"
  (cd "$w/r" && tar -czf "$_d/download/$_v/$_s-$_v-linux-$A.tar.gz" opt) || exit 1
  (cd "$_d/download/$_v" && sha256sum "$_s-$_v-linux-$A.tar.gz" > SHA256SUMS) || exit 1
  printf '%s\n' "$_v" > "$_d/latest"
}
printf '%s\n' 'fleet dev.mavergreen.test.fleet fleet-repo' 'dep dev.mavergreen.test.dep dep-repo' \
  'dep2 dev.mavergreen.test.dep2 dep2-repo' > "$w/names"
export MAVERGREEN_PRODUCT_NAMES="$w/names" MAVERGREEN_RELEASES="file://$w/rel" MAVERGREEN_TAR_CACHE="$w/tars"
release dep2 3.0.0
release dep 2.0.0 dep2
rm -rf "$w/t"; mkdir -p "$w/t/opt/mavergreen/fleet/bin"; cp "$TRUE" "$w/t/opt/mavergreen/fleet/bin/true"
plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 'dep>=2.0.0'
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- sh -c "test -x '$w/root/opt/mavergreen/dep/bin/true' && test -x '$w/root/opt/mavergreen/dep2/bin/true' && test ! -e '$w/root/opt/mavergreen/dep/.mavergreen-archive-sha256' && test ! -e '$w/root/opt/mavergreen/dep/.mavergreen-tree-verified'"
[ "$rc" -eq 0 ] || fail "a requiring archive's requires, and theirs, are laid down before the command: $out"
printf '%s\n' "$out" | grep -qF "on-host-smoke: dep 2.0.0 at $w/root/opt/mavergreen/dep (required by fleet)" || fail "the require is named: $out"
printf '%s\n' "$out" | grep -qF "on-host-smoke: dep2 3.0.0 at $w/root/opt/mavergreen/dep2 (required by dep)" || fail "its own require is named: $out"
[ ! -e "$w/root/opt/mavergreen/dep" ] && [ ! -e "$w/root/opt/mavergreen/dep2" ] || fail "outside a guest or CI, the requires it laid down are removed"
echo "ok: on-host-smoke.sh lays down an archive's requires, recursively, and removes them after"

plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 'dep>=9.0.0'
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "dep>=9.0.0 (required by fleet) cannot be met" || fail "a floor the latest release does not meet fails: $rc $out"
printf '%s\n' 'fleet dev.mavergreen.test.fleet fleet-repo' 'dep dev.mavergreen.test.dep dep-repo' \
  'dep2 dev.mavergreen.test.dep2 dep2-repo' 'gone dev.mavergreen.test.gone gone-repo' > "$w/names"
plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 gone
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "gone (required by fleet): no latest release" || fail "a require with no release fails: $rc $out"
plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 dep
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
printf '%064d  dep-2.0.0-linux-%s.tar.gz\n' 0 "$A" > "$w/rel/Mavergreen/dep-repo/releases/download/2.0.0/SHA256SUMS"
rm -rf "$w/tars"
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "cannot fetch and verify dep 2.0.0's linux-$A archive (required by fleet)" \
  || fail "a require whose digest does not match fails: $rc $out"
[ ! -e "$w/root/opt/mavergreen/fleet" ] && [ ! -e "$w/root/opt/mavergreen/dep" ] || fail "a failed run removes what it laid down"
plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 sdk10-9
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "sdk10-9 (required by fleet): provisioned require not supported in on-host-smoke" \
  || fail "a provisioned require fails by name: $rc $out"
rm -rf "$w/tars"; release dep 2.0.0; release dep2 3.0.0 'dep>=9.0.0'
plist "$w/t/opt/mavergreen/fleet/mavergreen.plist" fleet 1.0.0 dep dep2
(cd "$w/t" && tar -czf "$w/dist/$G" opt) || exit 1; sums
run --sums "$w/dist/SHA256SUMS" "$w/dist/$G" -- true
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "dep>=9.0.0 (required by dep2) cannot be met" \
  || fail "a floor from a second product that requires a laid-down require is checked: $rc $out"
echo "ok: on-host-smoke.sh fails a require it cannot resolve, verify or meet"
