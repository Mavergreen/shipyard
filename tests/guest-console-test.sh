#!/bin/sh
# platform: host-agnostic -- the drain case needs Linux's accounting of a unix socket's send buffer, so it
#   runs only there; the rest runs anywhere with python3
#   usage: guest-console-test.sh
#          guest-console.py against fake guests on its console socket: it reads what the guest prints while
#          typing to it, so a guest that stops reading its console until its own output is read does not
#          deadlock it; the response file's server answers a GET while another connection sits idle; and a
#          guest that hangs up mid-typing ends the run with a named error, never a traceback.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
D="$here/../scripts/guest-console.py"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-console-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: guest-console: $*"; exit 1; }
command -v python3 > /dev/null 2>&1 || { echo "ok: (skipped: no python3)"; exit 0; }
ssh-keygen -q -t ed25519 -N '' -C t -f "$w/key" && ssh-keygen -q -t ed25519 -N '' -C t -f "$w/host" || fail "no ssh-keygen"
cat > "$w/t.py" <<'PY'
import importlib.util, os, re, socket, sys, threading, urllib.request
D, w, case = sys.argv[1:]
spec = importlib.util.spec_from_file_location("guest_console", D)
gc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gc)
gc.STEP = gc.BOOT = gc.INSTALL = 5
sock = os.path.join(w, "console")
srv = socket.socket(socket.AF_UNIX)
srv.bind(sock)
srv.listen(1)
seen = {}

def upto(c, tok):
    b = b""
    while not b.endswith(tok):
        d = c.recv(1)
        if not d:
            raise EOFError
        b += d
    return b

def drain_guest():
    # platform: a shell that writes 4 KB for every key (a redraw) and reads its next key only once that is
    #           written: unread, its output fills the socket, and it stops reading
    c, _ = srv.accept()
    c.sendall(b"login: "); upto(c, b"root\r"); c.sendall(b"netbsd# ")
    line = b""
    while True:
        d = c.recv(1)
        if not d:
            return
        c.sendall(b"\x08" * 4096)
        line += d
        if d == b"\r":
            m = re.search(rb"GUEST-(\d+)-\$\?-DONE", line)
            if m:
                c.sendall(b"\r\nGUEST-%s-0-DONE\r\nnetbsd# " % m.group(1))
            if line.startswith(b"/etc/rc.d/sshd restart"):
                seen["done"] = True
                c.close()
                return
            line = b""

def server_guest():
    c, _ = srv.accept()
    c.sendall(b"boot> "); upto(c, b"set tty com0\r"); c.sendall(b"\r\nboot> "); upto(c, b"boot\r")
    c.sendall(b"\r\n(I)nstall, (U)pgrade, (A)utoinstall or (S)hell? "); upto(c, b"a\r")
    c.sendall(b"\r\nResponse file location? [http://10.0.2.2/install.conf] ")
    url = upto(c, b"\r")[:-1].decode().replace("10.0.2.2", "127.0.0.1")
    port = int(re.search(r":(\d+)/", url).group(1))
    idle = socket.create_connection(("127.0.0.1", port))
    try:
        seen["conf"] = urllib.request.urlopen(url, timeout=5).read().decode()
    except OSError as e:
        seen["conf"] = "ERROR %s" % e
    idle.close()
    c.sendall(b"\r\nCONGRATULATIONS!\r\n")
    c.close()

def hangup_guest():
    c, _ = srv.accept()
    c.sendall(b"login: "); upto(c, b"root\r"); c.sendall(b"netbsd# ")
    c.recv(3)
    c.close()

guest = {"drain": drain_guest, "server": server_guest, "hangup": hangup_guest}[case]
if case == "drain":
    # platform: the driver's own send buffer is kept as small as Linux allows, as qemu's is effectively
    #           none: what it types waits on the guest reading it
    class Small(socket.socket):
        def connect(self, a):
            self.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 1)
            return super().connect(a)
    gc.socket.socket = Small
t = threading.Thread(target=guest, daemon=True)
t.start()
mode = "openbsd-install" if case == "server" else "netbsd"
sys.argv = ["guest-console.py", mode, sock, os.path.join(w, "log"), os.path.join(w, "key.pub")] \
    + ([] if case == "server" else [os.path.join(w, "host"), "serial-native"])
try:
    gc.main()
    print("EXIT 0")
except SystemExit as e:
    print("EXIT %s" % e.code)
except Exception as e:
    print("RAISED %s: %s" % (type(e).__name__, e))
t.join(10)
for k, v in sorted(seen.items()):
    print("SEEN %s %s" % (k, str(v).splitlines()[0] if str(v) else ""))
PY
run() { rm -f "$w/console" "$w/log"; python3 -I -B "$w/t.py" "$D" "$w" "$1" > "$w/out" 2>&1 || :; }
if [ "$(uname -s)" = Linux ]; then
  run drain
  grep -qx "EXIT 0" "$w/out" && grep -qx "SEEN done True" "$w/out" || fail "a guest that waits for its output to be read: $(cat "$w/out")"
  echo "ok: guest-console reads the guest's output while typing, so a guest that waits on it does not deadlock"
else
  echo "ok: (skipped the drain case: it needs Linux's unix socket accounting)"
fi
run server
grep -qx "EXIT 0" "$w/out" && grep -q "^SEEN conf System hostname = guest" "$w/out" \
  || fail "the response file with another connection idle: $(cat "$w/out")"
echo "ok: guest-console's response file is served while another connection sits idle"
run hangup
grep -q "^EXIT guest-console: the console closed" "$w/out" && ! grep -q "RAISED\|Traceback" "$w/out" \
  || fail "a guest that hangs up mid-typing: $(cat "$w/out")"
echo "ok: guest-console names a console that closes while it types"
