#!/bin/sh
# platform: host-agnostic
#   usage: apt-sources.sh SNAPSHOT ROOTS_DIR
#          Inside an Ubuntu build image (as root): point apt at Ubuntu's snapshot archive at SNAPSHOT
#          (YYYYMMDDTHHMMSSZ), verify each https host against the one root in ROOTS_DIR its chain ends
#          at (stage-apt-debs.sh puts them there), and make apt retry briefly. Exit 2 on bad usage.
# The live archive's index drops a locked version on its next update; the snapshot keeps it. The base
# image has no CA bundle, and the runner's store is never trusted.
set -eu
[ $# -eq 2 ] || { echo 'usage: apt-sources.sh SNAPSHOT ROOTS_DIR' >&2; exit 2; }
{
  echo "Acquire::https::snapshot.ubuntu.com::CaInfo \"$2/isrg-root-x1.pem\";"
  echo "Acquire::https::launchpad.net::CaInfo \"$2/isrg-root-x1.pem\";"
  echo "Acquire::https::launchpadlibrarian.net::CaInfo \"$2/digicert-global-root-g2.pem\";"
  # platform: the snapshot archive answers intermittent 5xx and timeouts (outages 2026-11-02 through
  #           2026-12-09); apt retries each fetch with backoff, briefly: fetch-debs.sh moves on to the
  #           next source rather than wait out one that is down.
  echo 'Acquire::Retries "2";'
  echo 'Acquire::http::Timeout "60";'
  echo 'Acquire::https::Timeout "60";'
} > /etc/apt/apt.conf.d/99mavergreen
sed -i -E "s#https?://(archive|security)\.ubuntu\.com/ubuntu/?#https://snapshot.ubuntu.com/ubuntu/$1/#" /etc/apt/sources.list
! grep -E '^deb .*(archive|security)\.ubuntu\.com' /etc/apt/sources.list
