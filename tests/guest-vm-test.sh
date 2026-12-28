#!/bin/sh
# platform: host-agnostic -- the fetch cases run anywhere; the run cases only on Linux, with qemu, qemu-img,
#   genisoimage and ssh stubbed (the stub ssh runs the guest's commands on this host, in a directory that
#   stands for the guest's /), so no KVM and no image are needed
#   usage: guest-vm-test.sh
#          guest.sh's freebsd and netbsd rows fetch the pinned image from the first mirror that serves it verified,
#          falling back to the archive and never trusting a checksum a mirror serves; refuse a malformed
#          line; boot it with a seed carrying the run's key and the guest's pinned host key, under KVM
#          when /dev/kvm is usable and through UEFI for arm64; try another port when one is taken; copy
#          the workspace in and back, refusing a hostile copy-back whole, with the script's status; and a run killed by TERM, by SIGKILL, or by
#          SIGKILL to its process group leaves no qemu and no copy of the image. A netbsd run boots through
#          OVMF with no seed: guest-console.py answers a stand-in console's boot menu, through a reboot, and
#          writes the run's keys there, and ssh is pinned to the host key that arrived; a console that
#          does not restart sshd fails the run. An openbsd run autoinstalls from its install image
#          (pinned whole, raw) onto a fresh disk, with answers guest-console.py serves, then boots the
#          disk single-user to write the run's keys; an installer that stops short fails the run.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
G="$here/../scripts/guest.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-vm-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: guest-vm: $*"; exit 1; }
if command -v shasum > /dev/null 2>&1; then sha() { shasum -a 256 "$1" | cut -c1-64; }; else sha() { sha256sum "$1" | cut -c1-64; }; fi
(
  . "$here/../scripts/guest-lib.sh"
  unset GUEST_FREEBSD_MIRRORS
  official="$(guest_freebsd_mirrors)"
  extra=https://ftpmirror.your.org/pub/FreeBSD-Archive/old-releases/VM-IMAGES
  case "$official" in (*your.org*) fail "a third party could set a new pin" ;; esac
  [ "$(guest_freebsd_pinned_mirrors)" = "$official
$extra" ] || fail "expected the extra archive last for pinned bytes"
  GUEST_FREEBSD_MIRRORS="first second"
  [ "$(guest_freebsd_pinned_mirrors)" = "$(printf 'first\nsecond')" ] || fail "mirror override ignored"
  unset GUEST_NETBSD_PKGSRC_HOST
  [ "$(guest_netbsd_pkgsrc_host)" = cdn.netbsd.org ] || fail "changed default package source"
  [ "$(GUEST_NETBSD_PKGSRC_HOST=ftp.jaist.ac.jp guest_netbsd_pkgsrc_host)" = ftp.jaist.ac.jp ] || fail "cannot select JAIST"
  if GUEST_NETBSD_PKGSRC_HOST=unknown guest_netbsd_pkgsrc_host; then fail "unknown package source" ; fi
  unset GUEST_NETBSD_MIRRORS
  official="$(guest_netbsd_mirrors)"
  case "$official" in (*ftp.fau.de*) fail "a third party could set a new NetBSD pin" ;; esac
  [ "$(guest_netbsd_pinned_mirrors)" = "$official
https://ftp.fau.de/netbsd" ] || fail "expected the extra NetBSD mirror last for pinned bytes"
  GUEST_NETBSD_MIRRORS="first second"
  [ "$(guest_netbsd_pinned_mirrors)" = "$(printf 'first\nsecond')" ] || fail "NetBSD mirror override ignored"
) || fail "guest mirror policy"
mkdir -p "$w/live/15.2-RELEASE/amd64/Latest" "$w/archive/15.2-RELEASE/amd64/Latest" "$w/cache" "$w/tmp"
f=FreeBSD-15.2-RELEASE-amd64-BASIC-CLOUDINIT-ufs.qcow2.xz
printf 'the image\n' > "$w/image"
command -v xz > /dev/null 2>&1 && xz -c "$w/image" > "$w/image.xz" || printf 'not xz\n' > "$w/image.xz"
good="$(sha "$w/image.xz")"
cp "$w/image.xz" "$w/archive/15.2-RELEASE/amd64/Latest/$f"
mkdir -p "$w/nbcdn/NetBSD-11.1/images" "$w/nbarchive/NetBSD-11.1/images"
nbf=NetBSD-11.1/images/NetBSD-11.1-amd64-live.img.gz
gzip -c "$w/image" > "$w/image.gz"
nbgood="$(sha "$w/image.gz")"
cp "$w/image.gz" "$w/nbarchive/$nbf"
mkdir -p "$w/obcdn/8.0/amd64" "$w/obcdn/8.0/arm64"
obgood="$(sha "$w/image")"
printf 'freebsd amd64 15.2 %s\nfreebsd arm64 15.2 %s\nnetbsd amd64 11.1 %s\nnetbsd arm64 11.1 %s\nopenbsd amd64 8.0 %s\nopenbsd arm64 8.0 %s\n' "$good" "$good" "$nbgood" "$nbgood" "$obgood" "$obgood" > "$w/pin"
export GUEST_IMAGES_PIN="$w/pin" MAVERGREEN_GUEST_CACHE="$w/cache" SHIPYARD_FETCH_BACKOFF=0 SHIPYARD_FETCH_TRIES=1
export GUEST_FREEBSD_MIRRORS="file://$w/live file://$w/archive" GUEST_NETBSD_MIRRORS="file://$w/nbcdn file://$w/nbarchive" GUEST_OPENBSD_MIRRORS="file://$w/obcdn"
expect() {  # spec: $1 = label, $2 = exit status, $3 = phrase on stderr, the rest = guest.sh's arguments
  l=$1 want=$2 phrase=$3; shift 3
  rc=0; sh "$G" "$@" > "$w/out" 2> "$w/err" || rc=$?
  [ "$rc" = "$want" ] || fail "$l: exit $rc, wanted $want: $(cat "$w/err")"
  grep -qF -- "$phrase" "$w/err" || fail "$l: stderr lacks '$phrase': $(cat "$w/err")"
}
expect "a release only the archive has" 0 "live/15.2-RELEASE/amd64/Latest/$f" fetch --os freebsd --arch amd64
[ "$(cat "$w/out")" = "$w/cache/$good.qcow2.xz" ] || fail "fetch printed '$(cat "$w/out")'"
cmp -s "$w/cache/$good.qcow2.xz" "$w/image.xz" || fail "the archive's image is not what was cached"
rm -f "$w/cache/$good.qcow2.xz"
printf 'swapped\n' > "$w/live/15.2-RELEASE/amd64/Latest/$f"
printf 'SHA256 (%s) = %s\n' "$f" "$(sha "$w/live/15.2-RELEASE/amd64/Latest/$f")" > "$w/live/15.2-RELEASE/amd64/Latest/CHECKSUM.SHA256"
expect "a mirror serving swapped bytes, with a checksum file to match" 0 "not the pinned $good" fetch --os freebsd --arch amd64
cmp -s "$w/cache/$good.qcow2.xz" "$w/image.xz" || fail "the swapped bytes were cached"
rm -f "$w/cache/$good.qcow2.xz" "$w/archive/15.2-RELEASE/amd64/Latest/$f"
expect "no mirror with the pinned bytes" 1 "cannot fetch freebsd amd64 15.2 verified" fetch --os freebsd --arch amd64
cp "$w/image.xz" "$w/archive/15.2-RELEASE/amd64/Latest/$f"
rm -f "$w/live/15.2-RELEASE/amd64/Latest/$f"
echo "ok: a freebsd image comes verified from the first mirror that has the pinned bytes, the archive included"
printf 'swapped\n' > "$w/nbcdn/$nbf"
expect "a netbsd release the cdn serves swapped and the archive has" 0 "nbcdn/$nbf" fetch --os netbsd --arch amd64
[ "$(cat "$w/out")" = "$w/cache/$nbgood.img.gz" ] && cmp -s "$w/cache/$nbgood.img.gz" "$w/image.gz" \
  || fail "netbsd fetch printed '$(cat "$w/out")'"
rm -f "$w/nbcdn/$nbf"
echo "ok: a netbsd image comes verified from cdn.netbsd.org, else the archive, against the pin alone"
printf 'swapped\n' > "$w/obcdn/8.0/amd64/install80.img"
expect "an openbsd image the cdn serves swapped" 1 "not the pinned $obgood" fetch --os openbsd --arch amd64
cp "$w/image" "$w/obcdn/8.0/amd64/install80.img"; cp "$w/image" "$w/obcdn/8.0/arm64/install80.img"
expect "an openbsd image" 0 "image openbsd amd64 8.0" fetch --os openbsd --arch amd64
[ "$(cat "$w/out")" = "$w/cache/$obgood.img" ] && cmp -s "$w/cache/$obgood.img" "$w/image" || fail "openbsd fetch printed '$(cat "$w/out")'"
echo "ok: an openbsd install image comes verified from cdn.openbsd.org against the pin alone"
printf 'freebsd amd64 15.2 %s https://example/x\n' "$good" > "$w/pin5"
# spec: tests/guest-vm-test.sh -- assigned apart, since an assignment before a function call outlives it in POSIX sh
GUEST_IMAGES_PIN="$w/pin5"
expect "a line with a URL" 64 "not OS ARCH VERSION SHA256" fetch --os freebsd --arch amd64
GUEST_IMAGES_PIN="$w/pin"
expect "no such version" 64 "has no freebsd amd64 15.0" fetch --os freebsd --arch amd64 --version 15.0
echo "ok: guest.sh refuses a freebsd line it cannot read"
if [ "$(uname -s)" != Linux ]; then
  # spec: .superpowers/QUEUE.md 365 -- the run cases stand in Linux's tools; a Mac's rows are proven by a real pass
  [ "$(uname -s)" = Darwin ] || expect "another host" 69 "only on a Linux or macOS host" run --os freebsd --arch amd64 "$w/pin"
  echo "ok: (the run cases run on Linux; a Mac's BSD rows are proven by a real pass)"
  exit 0
fi
command -v xz > /dev/null 2>&1 && command -v ssh-keygen > /dev/null 2>&1 && command -v setsid > /dev/null 2>&1 \
  || { echo "ok: (skipped the run cases: this Linux lacks xz, ssh-keygen or setsid)"; exit 0; }

mkdir -p "$w/bin" "$w/g/root" "$w/ws" "$w/seedcopy"
cat > "$w/bin/qemu-system-x86_64" <<EOF
#!/bin/sh
if [ "\$1 \$2" = "-accel help" ]; then printf 'Accelerators supported in QEMU binary:\ntcg\n'; [ ! -f "$w/hvf" ] || echo hvf; exit 0; fi
n=\$(( \$(cat "$w/qemu.n" 2>/dev/null || echo 0) + 1 )); echo \$n > "$w/qemu.n"
printf '%s\n' "\$*" > "$w/qemu.args.\$n"
if [ -f "$w/busy" ] && [ \$n = 1 ]; then echo "qemu: -nic user,hostfwd=...: Could not set up host forwarding rule" >&2; exit 1; fi
echo \$\$ > "$w/qemu.pid"
sock=\$(printf '%s\n' "\$*" | sed -n 's/.*-serial unix:\([^,]*\),server.*/\1/p')
case "\$*" in (*-no-reboot*) m=openbsd-install ;; (*/disk.qcow2*) m=openbsd ;; (*) m=netbsd ;; esac
[ -z "\$sock" ] || exec python3 -I "$w/console.py" "\$sock" "$w" "\${0##*-}" "\$m"
exec sleep 600
EOF
cp "$w/bin/qemu-system-x86_64" "$w/bin/qemu-system-aarch64"
# platform: the stand-in console plays NetBSD's efiboot menu twice (resize_root reboots once) and a root
#           shell, records what was typed, and keeps the host key it was given for the stub ssh to pin;
#           for aarch64 the firmware's console is serial, so the menu answers itself, and a key typed
#           into it is recorded in console-menu-typed. For openbsd it plays the installer, fetching the
#           answers it is pointed at into console-install.conf and console-disklabel (unless
#           $w/install-fails, when it closes first), then a single-user first boot (dropping the b of the
#           first boot -s, with a new prompt, while $w/boot-drops exists). A step that echoes
#           GUEST-<k>-$?-DONE is answered with its number and status: 1 for a line starting with what
#           $w/step-fails holds, after the step before's status again, as a redraw could show it
cat > "$w/console.py" <<'PY'
import base64, os, re, socket, sys
sock, w, qarch, mode = sys.argv[1:]
srv = socket.socket(socket.AF_UNIX); srv.bind(sock); srv.listen(1)
c, _ = srv.accept()
def upto(tok):
    b = b''
    while not b.endswith(tok):
        d = c.recv(1)
        if not d:
            sys.exit(0)
        b += d
    return b
if mode == 'openbsd-install':
    import urllib.request
    c.sendall(b'boot> ')
    if qarch != 'aarch64':
        upto(b'set tty com0\r'); c.sendall(b'\r\nboot> ')
    upto(b'boot\r')
    c.sendall(b'\r\n(I)nstall, (U)pgrade, (A)utoinstall or (S)hell? '); upto(b'a\r')
    c.sendall(b'\r\nResponse file location? [http://10.0.2.2/install.conf] ')
    url = upto(b'\r')[:-1].decode().replace('10.0.2.2', '127.0.0.1')
    if os.path.exists(w + '/install-fails'):
        sys.exit(0)
    conf = urllib.request.urlopen(url).read().decode()
    open(w + '/console-install.conf', 'w').write(conf)
    dl = re.search(r'disklabel = (\S+)', conf).group(1).replace('10.0.2.2', '127.0.0.1')
    open(w + '/console-disklabel', 'wb').write(urllib.request.urlopen(dl).read())
    c.sendall(b'\r\nCONGRATULATIONS! Your OpenBSD install has been successfully completed!\r\nsyncing disks... done\r\n')
    sys.exit(0)
elif mode == 'openbsd':
    c.sendall(b'boot> ')
    if os.path.exists(w + '/boot-drops'):
        upto(b'boot -s\r'); c.sendall(b'\r\nbooting hd0a:oot: -s: open hd0a:oot: No such file or directory\r\n failed(2). will try /bsd\r\nboot> ')
    upto(b'boot -s\r')
    c.sendall(b'\r\nEnter pathname of shell or RETURN for sh: '); upto(b'\r')
elif qarch == 'aarch64':
    c.sendall(b'Option 1 will be chosen in 0 seconds.\r\n\r\nNetBSD/evbarm (guest) (constty)\r\n\r\nlogin: ')
    if upto(b'\r') != b'root\r':
        open(w + '/console-menu-typed', 'w').close()
else:
    for _ in range(2):
        c.sendall(b'Option 1 will be chosen in 5 seconds.\r\n'); upto(b' ')
        c.sendall(b'Option: [1]:'); upto(b'3\r')
        c.sendall(b'\r\n> '); upto(b'consdev com0\r'); upto(b'\r')
        c.sendall(b'> '); upto(b'boot\r')
    c.sendall(b'\r\nNetBSD/amd64 (guest) (constty)\r\n\r\nlogin: '); upto(b'root\r')
c.sendall(b'netbsd# ')
lines = []
while True:
    raw = upto(b'\r')[:-1].decode()
    m = re.fullmatch(r"(.*); echo GUEST-(\d+)-\$\?-DONE", raw)
    l, k = (m.group(1), int(m.group(2))) if m else (raw, None)
    lines.append(l)
    st = 1 if (os.path.exists(w + '/step-fails') and l.startswith(open(w + '/step-fails').read().strip())) \
        or (os.path.exists(w + '/sshd-fails') and l.startswith('/etc/rc.d/sshd restart')) else 0
    if k is not None and st:
        c.sendall(b'\r\nGUEST-%d-0-DONE' % (k - 1))
    c.sendall(b'\r\nnetbsd# ' if k is None else b'\r\nGUEST-%d-%d-DONE\r\nnetbsd# ' % (k, st))
    if l.startswith('/etc/rc.d/sshd restart'):
        break
    if l == 'sync':
        upto(b'exit\r')
        break
t = '\n'.join(lines)
open(w + '/console-lines', 'w').write(t + '\n')
k = os.open(w + '/console-hostkey', os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(k, base64.b64decode(''.join(re.findall(r"printf '%s' '([A-Za-z0-9+/=]+)' >> /tmp/.guest-hk", t)))); os.close(k)
while c.recv(4096):
    pass
PY
printf '#!/bin/sh\nexit 0\n' > "$w/bin/qemu-img"
for t in xz curl; do
  real="$(command -v "$t")"
  cat > "$w/bin/$t" <<EOF
#!/bin/sh
if [ -f "$w/hang" ]; then
  o=; prev=; for a do [ "\$prev" != -o ] || o=\$a; prev=\$a; done
  if [ -n "\$o" ]; then echo partial > "\$o"; else echo partial; fi
  touch "$w/hanging"; exec sleep 300
fi
exec "$real" "\$@"
EOF
done
real_id="$(command -v id)"
cat > "$w/bin/id" <<EOF
#!/bin/sh
if [ -f "$w/root" ] && [ "\$1" = -u ]; then echo 0; else exec "$real_id" "\$@"; fi
EOF
cat > "$w/bin/genisoimage" <<EOF
#!/bin/sh
for a do case "\$a" in (*/user-data|*/meta-data) cp "\$a" "$w/seedcopy/" ;; esac; done
for a do case "\$prev" in (-output) : > "\$a" ;; esac; prev=\$a; done
EOF
# platform: the stub ssh stands for the guest: it answers once qemu is "up", maps /ws and /root to $w/g, and
#           dies, as ssh does, once qemu is gone; as ssh would, it trusts the guest only with
#           StrictHostKeyChecking=yes and the host key the seed gave it pinned for that port in known_hosts;
#           with $w/evil.tar present it serves that as the guest's /ws. The stub xz and curl hang, with a
#           part written, while $w/hang exists; the stub id says root while $w/root exists
cat > "$w/bin/ssh" <<EOF
#!/bin/sh
kh= strict= port=
while [ \$# -gt 0 ]; do
  case "\$1" in
    (root@127.0.0.1) shift; break ;;
    (-p) port=\$2; shift 2 ;;
    (-o) case "\$2" in (UserKnownHostsFile=*) kh=\${2#*=} ;; (StrictHostKeyChecking=*) strict=\${2#*=} ;; esac; shift 2 ;;
    (-F|-i) shift 2 ;;
    (*) shift ;;
  esac
done
q=\$(cat "$w/qemu.pid" 2>/dev/null) || exit 255
env kill -0 "\$q" 2>/dev/null || exit 255
grep -q "hostfwd=tcp:127.0.0.1:\$port-" "$w/qemu.args.\$(cat "$w/qemu.n")" || exit 255
if [ -f "$w/console-hostkey" ]; then hk=\$(ssh-keygen -y -f "$w/console-hostkey" 2>/dev/null | cut -d' ' -f1,2)
else hk=\$(sed -n 's/^  ed25519_public: \\([^ ]* [^ ]*\\).*/\\1/p' "$w/seedcopy/user-data"); fi
[ "\$strict" = yes ] && [ -n "\$kh" ] && [ -n "\$hk" ] && grep -qxF "[127.0.0.1]:\$port \$hk" "\$kh" \
  || { echo "Host key verification failed." >&2; exit 255; }
case "\$*" in ("cd /ws && find "*) [ ! -f "$w/evil.tar" ] || exec cat "$w/evil.tar" ;; esac
c=\$(printf '%s' "\$*" | sed "s#/ws#$w/g/ws#g; s#/root#$w/g/root#g")
if [ "\$c" = "sh -s" ]; then sed "s#/ws#$w/g/ws#g; s#/root#$w/g/root#g" > "$w/runner"; set -- "$w/runner"; else set -- -c "\$c"; fi
{ setsid sh "\$@" <&3 3<&- & p=\$!; } 3<&0
while env kill -0 "\$p" 2>/dev/null; do env kill -0 "\$q" 2>/dev/null || { env kill -KILL -- "-\$p"; exit 255; }; sleep 1; done
wait "\$p"
EOF
# platform: OpenBSD's copy-back runs pax, which a Linux host may lack: this one does what OpenBSD 8.0's pax -w -d
#           does with names a line each on stdin (an archive of exactly those, no descent), and with none (no
#           bytes at all, not an empty archive)
cat > "$w/bin/pax" <<'EOF'
#!/usr/bin/env python3
import sys, tarfile
assert sys.argv[1:] == ['-w', '-d'], sys.argv
names = sys.stdin.read().splitlines()
if names:
    with tarfile.open(fileobj=sys.stdout.buffer, mode='w|', format=tarfile.USTAR_FORMAT) as t:
        for n in names:
            t.add(n, recursive=False)
EOF
chmod +x "$w/bin/"*
PATH="$w/bin:$PATH"; export PATH TMPDIR="$w/tmp"
reset() { rm -rf "$w/g/ws" "$w/qemu."* "$w/busy" "$w/console-"* "$w/sshd-fails" "$w/install-fails" "$w/step-fails" "$w/boot-drops" "$w/seedcopy/"*; mkdir -p "$w/g/ws"; }
printf 'from the host\n' > "$w/ws/in"
printf 'cat in > out\necho "$GUEST_OS $GUEST_ARCH" > who\n' > "$w/s.sh"
reset
expect "a run" 0 "up under" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
[ "$(cat "$w/ws/out")" = "from the host" ] || fail "the workspace did not go in and come back"
[ "$(cat "$w/ws/who")" = "freebsd amd64" ] || fail "GUEST_OS and GUEST_ARCH: $(cat "$w/ws/who")"
if [ "$(uname -m)" = x86_64 ] && [ -r /dev/kvm ] && [ -w /dev/kvm ]; then a=kvm; else a=tcg; fi
grep -q -- "-accel $a" "$w/qemu.args.1" || fail "not under $a: $(cat "$w/qemu.args.1")"
grep -q '^      - ssh-ed25519 ' "$w/seedcopy/user-data" || fail "the seed carries no client key: $(cat "$w/seedcopy/user-data")"
grep -q 'BEGIN OPENSSH PRIVATE KEY' "$w/seedcopy/user-data" && grep -q '^  ed25519_public: ssh-ed25519 ' "$w/seedcopy/user-data" \
  || fail "the seed carries no host key"
grep -qx '      PermitRootLogin prohibit-password' "$w/seedcopy/user-data" || fail "the seed does not let root in by key"
[ -z "$(ls -A "$w/tmp")" ] || fail "a run left $(ls "$w/tmp")"
echo "ok: a freebsd run boots a seed with the run's keys, copies the workspace in and back, and leaves nothing"
reset
printf 'exit 7\n' > "$w/s7.sh"
expect "a failing script" 7 "up under" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s7.sh"
reset; : > "$w/busy"
expect "a taken port" 0 "up under" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
p1=$(sed -n 's/.*hostfwd=tcp:127.0.0.1:\([0-9]*\)-.*/\1/p' "$w/qemu.args.1")
p2=$(sed -n 's/.*hostfwd=tcp:127.0.0.1:\([0-9]*\)-.*/\1/p' "$w/qemu.args.2")
[ -n "$p1" ] && [ -n "$p2" ] && [ "$p1" != "$p2" ] || fail "a taken port was not followed by another: $p1 $p2"
reset
printf 'efi\n' > "$w/efi.fd"
export GUEST_EFI="$w/efi.fd"
expect "arm64" 0 "up under" run --os freebsd --arch arm64 --workspace "$w/ws" "$w/s.sh"
grep -q "if=pflash,format=raw,readonly=on,file=" "$w/qemu.args.1" && grep -q -- "-machine virt" "$w/qemu.args.1" \
  || fail "arm64 does not boot through UEFI: $(cat "$w/qemu.args.1")"
[ "$(cat "$w/ws/who")" = "freebsd arm64" ] || fail "arm64's GUEST_ARCH: $(cat "$w/ws/who")"
echo "ok: a freebsd run returns the script's status, takes another port when one is taken, and boots arm64 through UEFI"
# spec: scripts/guest-lib.sh guest_accel -- hvf when qemu lists it and the host is the guest's arch, after kvm
if [ "$a" = tcg ] && [ "$(uname -m)" = x86_64 ]; then
  reset; : > "$w/hvf"
  expect "a run where qemu lists hvf" 0 "under hvf" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
  grep -q -- "-accel hvf -cpu host" "$w/qemu.args.1" || fail "not under hvf: $(cat "$w/qemu.args.1")"
  reset; : > "$w/hvf"
  expect "an arm64 run where qemu lists hvf, on x86_64" 0 "under TCG, not KVM or HVF" run --os freebsd --arch arm64 --workspace "$w/ws" "$w/s.sh"
  grep -q -- "-accel tcg" "$w/qemu.args.1" || fail "hvf for another arch's guest: $(cat "$w/qemu.args.1")"
  rm -f "$w/hvf"
  echo "ok: hvf is picked when qemu lists it for a guest of the host's arch, and tcg for another arch"
elif [ "$a" = kvm ]; then
  reset; : > "$w/hvf"
  expect "a run where qemu lists hvf, with KVM usable" 0 "under kvm" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
  grep -q -- "-accel kvm -cpu host" "$w/qemu.args.1" || fail "hvf before kvm: $(cat "$w/qemu.args.1")"
  rm -f "$w/hvf"
  echo "ok: kvm is picked before an hvf qemu lists, where /dev/kvm is usable"
fi
mkdir -p "$w/ovmf"; printf 'code\n' > "$w/ovmf/OVMF_CODE_4M.fd"; printf 'vars\n' > "$w/ovmf/OVMF_VARS_4M.fd"
GUEST_OVMF="$w/ovmf/OVMF_CODE_4M.fd"; export GUEST_OVMF
reset
expect "netbsd" 0 "up under" run --os netbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
[ "$(cat "$w/ws/out")" = "from the host" ] && [ "$(cat "$w/ws/who")" = "netbsd amd64" ] || fail "netbsd: the workspace did not go in and come back"
grep -q "if=pflash,format=raw,readonly=on,file=.*/efi.fd" "$w/qemu.args.1" && grep -q -- "-serial unix:" "$w/qemu.args.1" \
  && grep -q "format=raw,file=.*/disk.raw" "$w/qemu.args.1" && ! grep -q seed.iso "$w/qemu.args.1" \
  || fail "netbsd does not boot its raw disk through OVMF with a console and no seed: $(cat "$w/qemu.args.1")"
grep -q "^printf '%s\\\\n' 'ssh-ed25519 [^']*' > /root/.ssh/authorized_keys\$" "$w/console-lines" \
  && grep -qxF "printf '%s\\n' 'HostKey /etc/ssh/ssh_host_ed25519_key' 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config" "$w/console-lines" \
  || fail "the console was not given the run's key and sshd's lines: $(cat "$w/console-lines")"
[ -z "$(ls -A "$w/tmp")" ] || fail "a netbsd run left $(ls "$w/tmp")"
reset; : > "$w/sshd-fails"
expect "a console where sshd does not restart" 1 "did not take the run's keys" run --os netbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
reset
expect "netbsd arm64" 0 "up under" run --os netbsd --arch arm64 --workspace "$w/ws" "$w/s.sh"
[ "$(cat "$w/ws/who")" = "netbsd arm64" ] || fail "netbsd arm64: the workspace did not go in and come back"
if [ "$(uname -m)" = x86_64 ]; then
  grep -q -- "-smp 1 " "$w/qemu.args.1" || fail "an emulated netbsd guest has more than one CPU: $(cat "$w/qemu.args.1")"
  reset
  GUEST_CPUS=3; export GUEST_CPUS
  expect "netbsd arm64 with GUEST_CPUS" 0 "up under" run --os netbsd --arch arm64 --workspace "$w/ws" "$w/s.sh"
  unset GUEST_CPUS
  grep -q -- "-smp 3 " "$w/qemu.args.1" || fail "GUEST_CPUS does not size an emulated netbsd guest: $(cat "$w/qemu.args.1")"
fi
grep -q "if=pflash,format=raw,readonly=on,file=.*/efi.fd" "$w/qemu.args.1" && grep -q -- "-machine virt" "$w/qemu.args.1" \
  && grep -q -- "-serial unix:" "$w/qemu.args.1" && ! grep -q seed.iso "$w/qemu.args.1" \
  || fail "netbsd arm64 does not boot through UEFI with a console and no seed: $(cat "$w/qemu.args.1")"
[ ! -e "$w/console-menu-typed" ] || fail "netbsd arm64: keys were typed into a menu its serial console answers itself"
reset
expect "openbsd" 0 "up under" run --os openbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
[ "$(cat "$w/ws/out")" = "from the host" ] && [ "$(cat "$w/ws/who")" = "openbsd amd64" ] || fail "openbsd: the workspace did not go in and come back"
grep -q -- "-no-reboot" "$w/qemu.args.1" && grep -q "id=media,format=raw,readonly=on,file=$w/cache/$obgood.img" "$w/qemu.args.1" \
  && grep -q "drive=target,addr=0x4" "$w/qemu.args.1" && grep -q "drive=media,addr=0x5" "$w/qemu.args.1" \
  && grep -q "if=pflash,format=raw,readonly=on,file=.*/efi.fd" "$w/qemu.args.1" \
  || fail "openbsd does not install from its image onto a pinned target through OVMF: $(cat "$w/qemu.args.1")"
! grep -q -- "-no-reboot\|id=media" "$w/qemu.args.2" && grep -q "format=qcow2,file=.*/disk.qcow2" "$w/qemu.args.2" \
  || fail "openbsd's first boot is not the installed disk alone: $(cat "$w/qemu.args.2")"
grep -q '^Public ssh key for root account = ssh-ed25519 ' "$w/console-install.conf" \
  && grep -qx 'Allow root ssh login = prohibit-password' "$w/console-install.conf" && grep -q '^/ ' "$w/console-disklabel" \
  || fail "the installer was not served the run's answers: $(cat "$w/console-install.conf" "$w/console-disklabel")"
grep -qx 'echo library_aslr=NO >> /etc/rc.conf.local' "$w/console-lines" && grep -qx 'rm -f /var/db/kernel.SHA256 /etc/rc.firsttime' "$w/console-lines" \
  && grep -qxF "usermod -p '*************' root" "$w/console-lines" \
  || fail "the first boot did not skip relinking and disable root's password: $(cat "$w/console-lines")"
[ -z "$(ls -A "$w/tmp")" ] || fail "an openbsd run left $(ls "$w/tmp")"
reset
printf 'cat in > /dev/null\n' > "$w/still.sh"
expect "an openbsd run that changes nothing in /ws" 0 "up under" run --os openbsd --arch amd64 --workspace "$w/ws" "$w/still.sh"
[ "$(cat "$w/ws/out")" = "from the host" ] || fail "openbsd: a run that changed nothing changed the workspace"
reset; printf 'from the host\n' > "$w/ws/out"
expect "a netbsd run that changes nothing in /ws" 0 "up under" run --os netbsd --arch amd64 --workspace "$w/ws" "$w/still.sh"
[ "$(cat "$w/ws/out")" = "from the host" ] || fail "netbsd: a run that changed nothing changed the workspace"
reset
expect "openbsd arm64" 0 "up under" run --os openbsd --arch arm64 --workspace "$w/ws" "$w/s.sh"
[ "$(cat "$w/ws/who")" = "openbsd arm64" ] || fail "openbsd arm64: the workspace did not go in and come back"
grep -q -- "-machine virt" "$w/qemu.args.1" && grep -q "drive=target,addr=0x4" "$w/qemu.args.1" \
  && grep -q "drive=media,addr=0x5" "$w/qemu.args.1" || fail "openbsd arm64 does not install onto a pinned target: $(cat "$w/qemu.args.1")"
reset; : > "$w/boot-drops"
expect "a loader that drops a byte of boot -s" 0 "up under" run --os openbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
echo "ok: an openbsd first boot types boot -s again at a new prompt when the loader dropped a byte of it"
reset; printf 'usermod' > "$w/step-fails"
expect "a first-boot step that fails" 1 "(usermod) exited 1" run --os openbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
reset; printf 'mkdir -p /root/.ssh' > "$w/step-fails"
expect "a netbsd step that fails" 1 "(mkdir) exited 1" run --os netbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
reset; : > "$w/install-fails"
expect "an installer that stops short" 1 "did not take its answers" run --os openbsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
echo "ok: an openbsd run, amd64 or arm64, autoinstalls from its image with the answers it serves, then writes the run's keys single-user"
echo "ok: a netbsd run boots amd64 through OVMF and arm64 through UEFI, writes the run's keys over the console, and pins ssh to them"
printf 'echo started > started\nsleep 300\n' > "$w/slow.sh"
gone() {  # spec: $1 = label; no stub qemu and no copy of the image within 10s
  i=0
  while { [ -f "$w/qemu.pid" ] && env kill -0 "$(cat "$w/qemu.pid")" 2>/dev/null; } || [ -n "$(ls -A "$w/tmp")" ]; do
    i=$((i + 1)); [ "$i" -le 10 ] || fail "$1: qemu or $(ls "$w/tmp") is left"
    sleep 1
  done
}
started() { i=0; until [ -f "$w/g/ws/started" ]; do i=$((i + 1)); [ "$i" -le 30 ] || fail "$1: the script never started: $(cat "$w/err")"; sleep 1; done; }
reset
sh "$G" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/slow.sh" 2> "$w/err" &
p=$!; started TERM
env kill -TERM "$p"; rc=0; wait "$p" || rc=$?
[ "$rc" = 143 ] || fail "TERM: exit $rc"
gone TERM
reset
sh "$G" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/slow.sh" 2> "$w/err" &
p=$!; started KILL
env kill -KILL "$p"; wait "$p" 2>/dev/null || :
gone KILL
reset
setsid sh -c 'echo $$ > "$1"; exec sh "$2" run --os freebsd --arch amd64 --workspace "$3" "$4" 2> "$5"' grp "$w/gpid" "$G" "$w/ws" "$w/slow.sh" "$w/err" &
p=$!; started "KILL to the group"
env kill -KILL -- "-$(cat "$w/gpid")"; wait "$p" 2>/dev/null || :
gone "KILL to the group"
echo "ok: a freebsd run killed by TERM, SIGKILL or SIGKILL to its group leaves no qemu and no copy of the image"
reset
printf 'old\n' > "$w/ws/kept"; printf 'old\n' > "$w/ws/changed"; chmod 444 "$w/ws/kept" "$w/ws/changed"
printf 'chmod u+w changed && printf "new\\n" > changed && chmod 444 changed\nmkdir -p made/deep && echo made > made/deep/f\n' > "$w/s-ro.sh"
expect "read-only files" 0 "up under" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s-ro.sh"
[ "$(cat "$w/ws/kept")" = old ] && [ "$(cat "$w/ws/changed")" = new ] && [ "$(cat "$w/ws/made/deep/f")" = made ] \
  || fail "read-only files: kept $(cat "$w/ws/kept"), changed $(cat "$w/ws/changed")"
chmod 644 "$w/ws/kept" "$w/ws/changed"; rm -rf "$w/ws/kept" "$w/ws/changed" "$w/ws/made"
echo "ok: only what the guest made or changed comes back, a read-only file it changed replaced, one it left alone untouched"
reset
: > "$w/root"
expect "root" 69 "refuses root" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
rm -f "$w/root"
echo "ok: a freebsd run refuses root"
mkdir -p "$w/outside"
snap() { find "$w/ws" "$w/outside" -exec ls -ldin --time-style=+%s.%N {} + | sort; find "$w/ws" "$w/outside" -type f -exec cat {} +; }
evil() {  # spec: $1 = label, $2 = what python3 puts in the archive the guest gives back; nothing may change
  reset
  python3 -I - "$w/evil.tar" "$w/outside" "$2" <<'PY'
import io, sys, tarfile
out, outside, kind = sys.argv[1:]
def add(t, name, data=b"pwned\n", **kw):
    i = tarfile.TarInfo(name); i.size = len(data)
    for k, v in kw.items(): setattr(i, k, v)
    t.addfile(i, io.BytesIO(data) if i.isreg() else None)
with tarfile.open(out, "w") as t:
    add(t, "./fine")
    if kind == "dotdot": add(t, "../pwn")
    if kind == "absolute": add(t, outside + "/pwn")
    if kind == "symlink":
        add(t, "./esc", b"", type=tarfile.SYMTYPE, linkname=outside)
        add(t, "./esc/pwn")
    if kind == "hardlink":
        add(t, "./h", b"", type=tarfile.LNKTYPE, linkname="./linked")
        add(t, "./h")
    if kind == "twice":
        add(t, "./kept", b"one\n"); add(t, "./kept", b"two\n")
    if kind == "device": add(t, "./pwn", b"", type=tarfile.CHRTYPE, devmajor=1, devminor=3)
    if kind == "file-to-dir": add(t, "./kept/inner")
    if kind == "dir-to-file": add(t, "./adir")
    if kind == "stage": add(t, "./.guest-stage.1/x")
PY
  snap > "$w/before"
  expect "$1" 1 "refused" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
  snap > "$w/after"
  cmp -s "$w/before" "$w/after" || fail "$1: a refused copy-back changed something: $(diff "$w/before" "$w/after" | head -5)"
  rm -f "$w/evil.tar"
}
printf 'mine\n' > "$w/ws/kept"; mkdir -p "$w/ws/adir"; printf 'outside\n' > "$w/outside/linked"; ln "$w/outside/linked" "$w/ws/linked"
evil "a ../ name" dotdot
evil "an absolute name" absolute
evil "a symlink, then a write through it" symlink
evil "a hardlink, then a write through it" hardlink
evil "a name twice" twice
evil "a device" device
evil "a file the guest made a directory" file-to-dir
evil "a directory the guest made a file" dir-to-file
evil "a name in the copy-back's stage" stage
ln -s "$w/outside" "$w/ws/esc"
reset
python3 -I - "$w/evil.tar" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w") as t:
    i = tarfile.TarInfo("./esc/pwn"); i.size = 6; t.addfile(i, io.BytesIO(b"pwned\n"))
PY
snap > "$w/before"
expect "a write through a symlink already in the workspace" 1 "refused" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
snap > "$w/after"
cmp -s "$w/before" "$w/after" || fail "a write through the workspace's own symlink changed something"
rm -f "$w/evil.tar" "$w/ws/esc"
echo "ok: a guest's /ws with a ../ or absolute name, a link, a device, a name twice or a changed kind is refused before anything is written"
reset
python3 -I - "$w/evil.tar" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w") as t:
    i = tarfile.TarInfo("./linked"); i.size = 4; t.addfile(i, io.BytesIO(b"new\n"))
    i = tarfile.TarInfo("./suid"); i.size = 6; i.mode = 0o6777; t.addfile(i, io.BytesIO(b"pwned\n"))
PY
expect "a file here hardlinked outside" 0 "up under" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/s.sh"
[ "$(cat "$w/outside/linked")" = outside ] || fail "the copy-back wrote through a hardlink to outside the workspace"
[ "$(cat "$w/ws/linked")" = new ] || fail "the guest's change to a hardlinked file did not arrive"
[ -f "$w/ws/suid" ] && [ -z "$(find "$w/ws/suid" -perm /6022)" ] || fail "a setuid file kept its bits: $(ls -l "$w/ws/suid")"
[ -z "$(find "$w/ws" -maxdepth 1 -name '.guest-stage.*')" ] || fail "the copy-back left its stage"
rm -rf "$w/evil.tar" "$w/ws/suid" "$w/ws/linked" "$w/ws/kept" "$w/ws/adir" "$w/outside"
echo "ok: a changed file replaces its entry here, never writing through a hardlink, and arrives with no setuid or group/other write"
hang() {  # spec: $1 = label; SIGKILL guest.sh while the stub xz or curl hangs, and nothing may be left
  reset; rm -f "$w/hanging"; : > "$w/hang"
  sh "$G" run --os freebsd --arch amd64 --workspace "$w/ws" "$w/slow.sh" 2> "$w/err" &
  p=$!
  i=0; until [ -f "$w/hanging" ]; do i=$((i + 1)); [ "$i" -le 30 ] || fail "$1: never reached the hang: $(cat "$w/err")"; sleep 1; done
  env kill -KILL "$p"; wait "$p" 2>/dev/null || :
  rm -f "$w/hang"
  gone "$1"
  i=0; while ls -A "$w/cache" | grep -v "^$nbgood.img.gz$" | grep -v "^$obgood.img$" | grep -qv "^$good.qcow2.xz$"; do
    i=$((i + 1)); [ "$i" -le 10 ] || fail "$1: left in the cache: $(ls -A "$w/cache")"; sleep 1
  done
}
hang "SIGKILL while unpacking"
mv "$w/cache/$good.qcow2.xz" "$w/image.cached"
hang "SIGKILL while fetching"
mv "$w/image.cached" "$w/cache/$good.qcow2.xz"
echo "ok: SIGKILL while fetching or unpacking leaves no copy, no stage and no half fetch"
