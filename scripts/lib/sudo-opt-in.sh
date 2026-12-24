# platform: host-agnostic
# spec: tests/sudo-opt-in-test.sh -- the family's one rule for a script's own sudo: definitions only (no exit,
#       $0 or set), sourced. A script tries sudo -n by itself only under CI (CI set, as on every GitHub runner)
#       or when its caller asked (MAVERGREEN_ALLOW_SUDO=1, or GUEST_ALLOW_SUDO=1, guest.sh's first name for
#       it), so a developer's passwordless sudo is never used unasked. A caller's SUDO=COMMAND is its own choice,
#       read by each script before it asks these.

shipyard_sudo_asked() {
  [ -n "${CI:-}" ] || [ "${MAVERGREEN_ALLOW_SUDO:-}" = 1 ] || [ "${GUEST_ALLOW_SUDO:-}" = 1 ]
}

shipyard_sudo_n() {
  shipyard_sudo_asked && command -v sudo > /dev/null 2>&1 && sudo -n true > /dev/null 2>&1
}

shipyard_sudo_unasked() {
  [ "${SUDO+set}" != set ] && ! shipyard_sudo_asked
}

SHIPYARD_SUDO_HINT="outside CI it tries sudo -n only when asked: set MAVERGREEN_ALLOW_SUDO=1 to let it"
