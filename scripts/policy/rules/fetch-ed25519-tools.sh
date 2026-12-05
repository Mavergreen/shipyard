#!/bin/sh
# platform: host-agnostic
# spec: tests/sign_and_appcast_signer.bats -- use the signer resolver shared with sign_and_appcast.sh.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
exec /bin/sh "$SELF/fetch_ed25519_tools.sh" "$@"
