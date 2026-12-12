#!/bin/sh
# platform: host-agnostic
#   usage: stage-apt-debs.sh DEST
#          Copy into DEST, a Docker build context, what its Dockerfile runs to install a locked
#          package set by hash: apt-sources.sh, fetch-debs.sh and the TLS roots apt-sources.sh names.
#          Stage before each image build and do not commit the copies; check-apt-debs.sh refuses stale
#          ones. Exit 2 on bad usage.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
[ $# -eq 1 ] && [ -d "$1" ] || { echo 'usage: stage-apt-debs.sh DEST (an existing directory)' >&2; exit 2; }
cp "$SELF/apt-sources.sh" "$SELF/fetch-debs.sh" "$SELF"/apt-roots/*.pem "$1/"
