#!/usr/bin/env python3
# platform: host-agnostic
"""Provision a booting BSD guest over its serial console, for guest-vm.sh. Run it with python3 -I.

    guest-console.py netbsd|openbsd SOCK LOG PUBKEY HOSTKEY [serial-native]
    guest-console.py openbsd-install SOCK LOG PUBKEY [serial-native]

Connects to qemu's serial console, a unix socket at SOCK (qemu -serial unix:SOCK,server=on,wait=off), and
copies everything the guest prints to LOG. serial-native says the firmware's console is serial already
(arm64), so nothing is typed to move it there.

netbsd: it answers efiboot's menu (space, 3, then consdev com0 and boot), and again if the guest reboots
(resize_root does, on a disk larger than the image). At the login prompt it logs in as root, which
NetBSD's own images let do with no password on the console.

openbsd-install: it boots the install image's bsd.rd (set tty com0 first, unless serial-native) and
answers (A)utoinstall with a response file it serves itself, on 127.0.0.1 at a port it picks, which the
guest reaches through qemu's user network as 10.0.2.2: root's authorized key is PUBKEY, its password
random (disabled at first boot), the sets those on the install image less X, games and manuals, on one
filesystem. Once the installer says it is done, it copies the console until the guest halts.

openbsd: the installed disk's first boot. It boots single-user (boot -s, typed again, up to three times, when
the loader drops a byte of it and prompts anew) and, in that root shell, which
needs no password, also turns off library reordering (library_aslr=NO in rc.conf.local) and kernel
relinking (no /var/db/kernel.SHA256, so reorder_kernel declines), removes rc.firsttime (fw_update and a
syspatch check), and stands in empty files for the keys nothing uses (isakmpd's and iked's, which never
start, and sshd's other host keys, which sshd_config no longer names; ssh-keygen -A remakes an empty one), so rc makes none; it disables
root's password and continues to multi-user.

netbsd and openbsd both check every step's status (each step echoes its number and status) and write PUBKEY as root's authorized key, HOSTKEY (a private ed25519 key) as the ssh
host key, and sshd_config lines naming only that host key (netbsd: and allowing root by key alone). It
then keeps copying the console to LOG until the guest closes it, and exits 0; it exits 1, naming what it
waited for and the console's last bytes, when a step times out or the console closes first. guest-vm.sh
treats ssh to the guest, pinned to HOSTKEY's public half, as the proof that every line arrived whole.
"""
import base64
import http.server
import re
import secrets
import socket
import sys
import threading
import time

# spec: scripts/guest-vm.sh -- the boot budget is GUEST_BOOT_TIMEOUT there; these bound single steps
STEP = 60
BOOT = 3600
# spec: https://man.openbsd.org/autoinstall.8 -- an install, the installer's kernel relink included, took
#       1005s on arm64 under TCG on pet (2026-12-23)
INSTALL = 3600

USAGE = ("usage: guest-console.py netbsd|openbsd SOCK LOG PUBKEY HOSTKEY [serial-native]\n"
         "       guest-console.py openbsd-install SOCK LOG PUBKEY [serial-native]")


def main():
    a = sys.argv[1:]
    mode = a[0] if a else ""
    n = 4 if mode == "openbsd-install" else 5
    if mode not in ("netbsd", "openbsd", "openbsd-install") or len(a) not in (n, n + 1) \
            or a[n:] not in ([], ["serial-native"]):
        sys.exit(USAGE)
    native = a[n:] == ["serial-native"]
    sock, logp, pubp = a[1:4]
    pub = open(pubp).read().strip()
    if not re.fullmatch(r"ssh-ed25519 [A-Za-z0-9+/=]+( [A-Za-z0-9@._-]+)?", pub):
        sys.exit("guest-console: %s is not one ed25519 public key" % pubp)
    hk = base64.b64encode(open(a[4], "rb").read()).decode() if n == 5 else ""
    s = socket.socket(socket.AF_UNIX)
    for _ in range(300):
        try:
            s.connect(sock)
            break
        except OSError:
            time.sleep(0.1)
    else:
        sys.exit("guest-console: no console at %s" % sock)
    log = open(logp, "ab", buffering=0)
    buf = [b""]

    def expect(rx, t):
        r = re.compile(rx.encode())
        end = time.time() + t
        while True:
            m = r.search(buf[0])
            if m:
                buf[0] = buf[0][m.end():]
                return m
            if time.time() > end:
                sys.exit("guest-console: no %r on the console after %ds: %r" % (rx, t, buf[0][-200:]))
            s.settimeout(max(0.1, end - time.time()))
            try:
                d = s.recv(65536)
            except socket.timeout:
                continue
            if not d:
                sys.exit("guest-console: the console closed waiting for %r: %r" % (rx, buf[0][-200:]))
            log.write(d)
            buf[0] = (buf[0] + d)[-65536:]

    def drain():
        s.setblocking(False)
        try:
            while True:
                d = s.recv(65536)
                if not d:
                    return
                log.write(d)
                buf[0] = (buf[0] + d)[-65536:]
        except (BlockingIOError, ConnectionResetError):
            pass
        finally:
            s.setblocking(True)

    def send(t):
        # spec: scripts/guest-console.py -- a byte at a time: efiboot reads EFI ConIn, which drops a burst.
        #       What the guest prints meanwhile is read as it comes: ksh redraws a long line for every key
        #       (OpenBSD single-user), and unread, that output fills the socket, the guest blocks writing its
        #       console and stops reading it, and the next byte never goes (arm64 under TCG, pet, 2026-12-23)
        for ch in t.encode():
            s.settimeout(STEP)
            try:
                s.sendall(bytes([ch]))
            except TimeoutError:
                sys.exit("guest-console: the guest read none of its console input for %ds" % STEP)
            except OSError as e:
                sys.exit("guest-console: the console closed while typing to it (%s)" % e.strerror)
            time.sleep(0.005)
            drain()

    def menu():
        # spec: https://man.netbsd.org/boot.cfg.5 -- "3. Drop to boot prompt"; a space first stops the countdown,
        #       since the key that does is consumed; consdev must settle before the next line arrives
        send(" ")
        expect(r"Option: ", STEP)
        time.sleep(0.3)
        send("3\r")
        expect(r"\n> ", STEP)
        send("consdev com0\r")
        time.sleep(1)
        send("\r")
        expect(r"> ", STEP)
        send("boot\r")

    def copy_rest():
        s.settimeout(None)
        while True:
            try:
                d = s.recv(65536)
            except ConnectionResetError:
                return
            if not d:
                return
            log.write(d)

    def run(cmds):
        # spec: scripts/guest-console.py -- each step echoes its own number and status, so a status is never
        #       read for another step (a prompt redrawn by ksh, or one left over, carries no number); the
        #       echo of the typed line holds a literal $?, which the pattern's digits never match
        for k, c in enumerate(cmds, 1):
            send("%s; echo GUEST-%d-$?-DONE\r" % (c, k))
            st = expect(r"GUEST-%d-(\d+)-DONE" % k, STEP).group(1)
            if st != b"0":
                sys.exit("guest-console: step %d (%s) exited %s in the guest" % (k, c.split(" ")[0], st.decode()))

    keys = ["umask 077", "mkdir -p /root/.ssh",
            "printf '%s\\n' '" + pub + "' > /root/.ssh/authorized_keys", ": > /tmp/.guest-hk"]
    keys += ["printf '%s' '" + hk[i:i + 100] + "' >> /tmp/.guest-hk" for i in range(0, len(hk), 100)]

    if mode == "openbsd-install":
        # spec: https://man.openbsd.org/autoinstall.8 -- each answer is matched by the question's text
        conf = "\n".join([
            "System hostname = guest",
            "Password for root account = " + secrets.token_hex(16),
            "Public ssh key for root account = " + pub,
            "Start sshd(8) by default = yes",
            "Allow root ssh login = prohibit-password",
            "Do you expect to run the X Window System = no",
            "Change the default console to com0 = yes",
            "Which speed should com0 use = 115200",
            "Setup a user = no",
            "What timezone are you in = UTC",
            "Which disk is the root disk = sd0",
            "Use (W)hole disk MBR, whole disk (G)PT or (E)dit = G",
            "URL to autopartitioning template for disklabel = http://10.0.2.2:%d/disklabel",
            "Use (A)uto layout, (E)dit auto layout, or create (C)ustom layout = a",
            "Location of sets = disk",
            "Is the disk partition already mounted = no",
            "Which disk contains the install media = sd1",
            "Which sd1 partition has the install sets = a",
            "Set name(s) = -x* -game* -man*",
            # platform: the install image is pinned whole by SHA-256 (scripts/guest-images.pin), and its
            #           sets directory carries no SHA256.sig
            "Directory does not contain SHA256.sig. Continue without verification = yes",
        ]) + "\n"
        files = {"/disklabel": b"/ 4G-* 100%\nswap 512M\n"}

        class H(http.server.BaseHTTPRequestHandler):
            # spec: https://docs.python.org/3/library/socketserver.html -- the request's socket timeout, and a
            #       thread per request, so an idle connection to this port cannot stall the installer's
            timeout = 30

            def do_GET(self):
                b = files.get(self.path)
                self.send_response(200 if b is not None else 404)
                self.end_headers()
                self.wfile.write(b or b"")

            def log_message(self, *args):
                pass

        srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        port = srv.server_address[1]
        files["/install.conf"] = (conf % port).encode()
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        expect(r"boot> ", BOOT)
        if not native:
            # spec: https://man.openbsd.org/boot.8 -- the installer's console follows the boot loader's tty
            send("set tty com0\r")
            expect(r"boot> ", STEP)
        send("boot\r")
        expect(r"\(I\)nstall, \(U\)pgrade, \(A\)utoinstall or \(S\)hell\? ", BOOT)
        send("a\r")
        expect(r"Response file location\?[^\n]*\] ", STEP)
        send("http://10.0.2.2:%d/install.conf\r" % port)
        expect(r"CONGRATULATIONS!", INSTALL)
        copy_rest()
        return

    if mode == "openbsd":
        # spec: https://man.openbsd.org/boot.8 -- boot -s: single-user, a root shell with no password
        expect(r"boot> ", BOOT)
        # platform: the loader can drop the first byte typed at its prompt (amd64 under TCG on a Mac's qemu
        #           11.1, 2026-12-24: "boot> oot -s", then "No such file" and a new prompt), so a new prompt
        #           is answered again
        for _ in range(3):
            send("boot -s\r")
            if expect(r"(Enter pathname of shell or RETURN for sh: )|(\nboot> )", BOOT).group(1):
                break
        else:
            sys.exit("guest-console: the boot loader took no boot -s in three tries: %r" % buf[0][-200:])
        send("\r")
        expect(r"# ", STEP)
        # spec: OpenBSD etc/rc -- reorder_libs returns when library_aslr is NO; make_keys and ssh-keygen -A
        #       make only keys that are missing; libexec/reorder_kernel declines when /bsd does not match
        #       /var/db/kernel.SHA256; rc.firsttime runs fw_update and a syspatch check once
        cmds = ["mount -uw /"] + keys + [
            "openssl base64 -d -A < /tmp/.guest-hk > /etc/ssh/ssh_host_ed25519_key && rm -f /tmp/.guest-hk",
            "ssh-keygen -y -f /etc/ssh/ssh_host_ed25519_key > /etc/ssh/ssh_host_ed25519_key.pub",
            "echo 'HostKey /etc/ssh/ssh_host_ed25519_key' >> /etc/ssh/sshd_config",
            "for f in /etc/ssh/ssh_host_rsa_key /etc/ssh/ssh_host_ecdsa_key /etc/ssh/ssh_host_mldsa44_ed25519_key"
            " /etc/isakmpd/private/local.key /etc/iked/private/local.key; do echo unused > $f; done",
            "usermod -p '*************' root",
            "echo library_aslr=NO >> /etc/rc.conf.local",
            "rm -f /var/db/kernel.SHA256 /etc/rc.firsttime"]
        run(cmds + ["sync"])
        send("exit\r")
        copy_rest()
        return

    while True:
        m = expect(r"(login: |will be chosen)", BOOT)
        if m.group(1) == b"login: ":
            break
        if not native:
            menu()
    send("root\r")
    expect(r"# ", STEP)
    cmds = keys + [
        "base64 -d < /tmp/.guest-hk > /etc/ssh/ssh_host_ed25519_key && rm -f /tmp/.guest-hk",
        "ssh-keygen -y -f /etc/ssh/ssh_host_ed25519_key > /etc/ssh/ssh_host_ed25519_key.pub",
        "printf '%s\\n' 'HostKey /etc/ssh/ssh_host_ed25519_key' 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config"]
    run(cmds + ["/etc/rc.d/sshd restart > /dev/null 2>&1"])
    copy_rest()


if __name__ == "__main__":
    main()
