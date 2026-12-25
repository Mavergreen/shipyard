#!/bin/sh
# platform: host-agnostic -- install@v1 runs it on Linux; on a Mac the family's pkgs own the prefix
#   usage: own-mavergreen-prefix.sh [--root DIR]
#          Makes DIR/usr/local/mavergreen and its .install-products (DIR default /) directories the caller
#          owns, so every family script after it writes the prefix with no sudo, whatever environment it runs
#          in. Each one missing or another user's is made with `install -d -o UID -g GID`: plainly when its
#          parent is writable, else under sudo -n (scripts/lib/sudo-opt-in.sh: under CI, or when asked with
#          MAVERGREEN_ALLOW_SUDO=1; SUDO= overrides). Only those two directories are made or change owner;
#          nothing beneath them is touched. With neither it changes nothing and says so on stderr, and the
#          scripts after it fall back as they always have. Exit 0 when both are the caller's or nothing
#          could be tried, 1 when a write it tried failed, 2 on a usage error.
# spec: tests/fetch_clang22.bats "scrubbed environment" -- the sudo CI asks for does not survive a build that
#       scrubs its environment (Recaulk's fixture-exec.sh runs env -i), so that build put clang22 and the SDKs
#       elsewhere than the build that kept CI, and their input keys differed (Recaulk run 51688822113). A
#       prefix the runner user owns needs no sudo after install, so both provision alike.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/sudo-opt-in.sh"
die() { echo "own-mavergreen-prefix: $*" >&2; exit 1; }
ROOT=/
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "usage: own-mavergreen-prefix.sh [--root DIR]" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
    *) echo "usage: own-mavergreen-prefix.sh [--root DIR]" >&2; exit 2 ;;
  esac
done
ROOT="${ROOT%/}"
MG="$ROOT/usr/local/mavergreen"
u="$(id -u)"; g="$(id -g)"
if [ "${SUDO+set}" != set ]; then
  SUDO=""; [ "$u" -eq 0 ] || ! shipyard_sudo_n || SUDO="sudo -n"
fi
for d in "$MG" "$MG/.install-products"; do
  # platform: test -O (owned by the effective uid) is in dash, bash and 10.9's sh alike
  if [ -d "$d" ] && [ -O "$d" ]; then continue; fi
  p="${d%/*}"
  while [ ! -d "$p" ]; do p="${p%/*}"; [ -n "$p" ] || p=/; done
  if [ ! -d "$d" ] && [ -w "$p" ]; then
    install -d "$d" || die "cannot make $d"
  elif [ -n "$SUDO" ]; then
    $SUDO install -d -o "$u" -g "$g" "$d" || die "cannot make $d owned by $u:$g"
  else
    echo "own-mavergreen-prefix: $d is not $(id -un)'s and there is no root or sudo to make it so; a script that writes the prefix will need its own${SHIPYARD_SUDO_HINT:+ ($SHIPYARD_SUDO_HINT)}" >&2
    exit 0
  fi
done
