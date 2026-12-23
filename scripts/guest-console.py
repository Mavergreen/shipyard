#!/usr/bin/env python3
# platform: host-agnostic
"""Provision a booting BSD guest over its serial console, for guest-vm.sh. Run it with python3 -I.

    guest-console.py OS SOCK LOG PUBKEY HOSTKEY [serial-native]

Connects to qemu's serial console, a unix socket at SOCK (qemu -serial unix:SOCK,server=on,wait=off), and
copies everything the guest prints to LOG. For OS netbsd it answers efiboot's menu (space, 3, then
consdev com0 and boot) unless serial-native says the firmware's console is serial already (arm64), and
answers it again if the guest reboots (resize_root does, on a disk larger than the image). At the login
prompt it logs in as root, which NetBSD's own images let do with no password on the console, and writes
PUBKEY as root's authorized key, HOSTKEY (a private ed25519 key) as the ssh host key, and sshd_config
lines naming only that host key and allowing root by key alone, then restarts sshd. It then keeps
copying the console to LOG until the guest closes it, and exits 0; it exits 1, naming what it waited for
and the console's last bytes, when a step times out or the console closes first. guest-vm.sh treats ssh
to the guest, pinned to HOSTKEY's public half, as the proof that every line arrived whole.
"""
import base64
import re
import socket
import sys
import time

# spec: scripts/guest-vm.sh -- the boot budget is GUEST_BOOT_TIMEOUT there; these bound single steps
STEP = 60
BOOT = 3600


def main():
    if len(sys.argv) not in (6, 7) or sys.argv[1] != "netbsd":
        sys.exit("usage: guest-console.py netbsd SOCK LOG PUBKEY HOSTKEY [serial-native]")
    sock, logp, pubp, hkp = sys.argv[2:6]
    native = sys.argv[6:] == ["serial-native"]
    pub = open(pubp).read().strip()
    hk = base64.b64encode(open(hkp, "rb").read()).decode()
    if not re.fullmatch(r"ssh-ed25519 [A-Za-z0-9+/=]+( [A-Za-z0-9@._-]+)?", pub):
        sys.exit("guest-console: %s is not one ed25519 public key" % pubp)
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

    def send(t):
        # spec: scripts/guest-console.py -- a byte at a time: efiboot reads EFI ConIn, which drops a burst
        for ch in t.encode():
            s.sendall(bytes([ch]))
            time.sleep(0.005)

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

    while True:
        m = expect(r"(login: |will be chosen)", BOOT)
        if m.group(1) == b"login: ":
            break
        if not native:
            menu()
    send("root\r")
    expect(r"# ", STEP)
    cmds = ["umask 077", "mkdir -p /root/.ssh",
            "printf '%s\\n' '" + pub + "' > /root/.ssh/authorized_keys", ": > /tmp/.guest-hk"]
    cmds += ["printf '%s' '" + hk[i:i + 100] + "' >> /tmp/.guest-hk" for i in range(0, len(hk), 100)]
    cmds += ["base64 -d < /tmp/.guest-hk > /etc/ssh/ssh_host_ed25519_key && rm -f /tmp/.guest-hk",
             "ssh-keygen -y -f /etc/ssh/ssh_host_ed25519_key > /etc/ssh/ssh_host_ed25519_key.pub",
             "printf '%s\\n' 'HostKey /etc/ssh/ssh_host_ed25519_key' 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config"]
    for c in cmds:
        send(c + "\r")
        expect(r"# ", STEP)
    send("/etc/rc.d/sshd restart > /dev/null 2>&1; echo GUEST-SSHD-$?-DONE\r")
    if expect(r"GUEST-SSHD-(\d+)-DONE", STEP).group(1) != b"0":
        sys.exit("guest-console: sshd did not restart with the run's host key")
    s.settimeout(None)
    while True:
        d = s.recv(65536)
        if not d:
            return
        log.write(d)


if __name__ == "__main__":
    main()
