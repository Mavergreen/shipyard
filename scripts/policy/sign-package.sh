#!/bin/sh
# platform: host-agnostic
# spec: tests/sign_and_appcast_key.bats -- the signer reads the private key on stdin without inheriting it in argv or the environment.
set -eu
[ "$#" = 2 ] || exit 2
unset SPARKLE_PRIVATE_KEY
exec "$1" -f - "$2"
