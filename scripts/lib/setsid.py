# platform: host-agnostic -- macOS has no setsid(1), and guest-vm.sh needs python3 already
# spec: tests/guest-test.sh -- usage: python3 -I setsid.py CMD [ARG...]: runs CMD in a session of its own, as
#       util-linux's setsid does. A process group leader cannot make a session, so then it forks: the child
#       runs CMD in the new session and this one waits, passing HUP, INT and TERM on, and exits with its status.
import os, signal, sys

if len(sys.argv) < 2:
    sys.stderr.write("usage: setsid.py CMD [ARG...]\n")
    sys.exit(64)
try:
    os.setsid()
except PermissionError:
    pid = os.fork()
    if pid == 0:
        os.setsid()
    else:
        for s in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
            signal.signal(s, lambda n, _f: os.kill(pid, n))
        while True:
            try:
                _, st = os.waitpid(pid, 0)
                break
            except InterruptedError:
                continue
        sys.exit(os.waitstatus_to_exitcode(st) if os.WIFEXITED(st) else 128 + os.WTERMSIG(st))
try:
    os.execvp(sys.argv[1], sys.argv[1:])
except OSError as e:
    sys.stderr.write("setsid.py: %s: %s\n" % (sys.argv[1], e.strerror))
    sys.exit(127)
