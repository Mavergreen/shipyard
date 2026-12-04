#!/bin/sh
# platform: host-agnostic
#   usage: VER="$(sh "$SHIPYARD_SCRIPTS/resolve-version.sh" "$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")")"
#          Prints the version mode for THIS run: "local" (a repackage, N+1) or "auto" (the shipped N).
#          env in: GITHUB_EVENT_NAME, LOCAL_RELEASE (the workflow's local_release input, as a string)
# spec: tests/release-mode-test.sh -- every job in one run must answer identically; a push, even one
#       carrying the input by accident, must not invent a new N.
set -eu

if [ "${GITHUB_EVENT_NAME:-}" != workflow_dispatch ]; then
  echo auto
  exit 0
fi
case "${LOCAL_RELEASE:-}" in
  true) echo local ;;
  false|'') echo auto ;;
  *) echo 'release-mode: LOCAL_RELEASE must be true, false, or unset' >&2;exit 2;;
esac
