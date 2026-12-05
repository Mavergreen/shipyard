#!/bin/sh
# platform: host-agnostic -- uses the verified Linux tarball or the portable package reader.
#   usage: fetch_ed25519_tools.sh DIR
#   Prints a fresh directory containing the signer and verifier from the pinned host asset.
#   ED25519_HOST selects the host branch for fixtures.
# spec: tests/sign_and_appcast_signer.bats -- obtain both exact tools from the same verified asset.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/lib/standalone-tree.sh"
die() { printf 'fetch_ed25519_tools: %s\n' "$*" >&2;exit 1; }
[ "$#" -eq 1 ] && [ -n "$1" ] || { echo 'usage: fetch_ed25519_tools.sh DIR' >&2;exit 2; }
version=$(awk '
  /^ED25519_VERSION=/ {
    n++
    sub(/^ED25519_VERSION=/,"")
    if ($0~/^[0-9][0-9A-Za-z._+-]*$/) selected=$0
  }
  END { if(n!=1 || selected=="")exit 1;print selected }
' "$SELF/ed25519.pin") || die "$SELF/ed25519.pin must name one ED25519_VERSION"
mkdir -p "$1" || die 'could not prepare the tools destination'
destination=$(CDPATH='' cd "$1" && pwd -P) || die 'could not resolve the tools destination'
work=$(mktemp -d "$destination/.ed25519-tools.XXXXXX") || die 'could not reserve a tools directory'
finished=no
trap '[ "$finished" = yes ] || rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$work/bin"
host=${ED25519_HOST:-$(uname -s)}
case "$host" in
  Linux) asset=ed25519-$version-linux-x86_64.tar.gz;;
  *) asset=ed25519-$version.pkg;;
esac
fetched=$(sh "$SELF/fetch-release-pkg.sh" ed25519 "$version" "$asset" "$work/download") ||
  case "$host" in
    Linux) die "could not fetch and verify $asset from ed25519 $version; pin a release that ships the Linux signer tarball";;
    *) die "could not fetch and verify $asset from ed25519 $version";;
  esac
if [ "$host" = Linux ];then
  tar -tzf "$fetched" > "$work/members" || die "could not read $asset"
else
  sh "$SELF/pkg_read.sh" volume "$fetched" "$work/volume" >/dev/null || die "could not read $asset"
fi
for tool in ed25519-sign ed25519-verify ed25519-keygen;do
  if [ "$host" = Linux ];then
    member=opt/mavergreen/ed25519/bin/$tool
    count=$(awk -v member="$member" '$0==member {n++} END {print n+0}' "$work/members")
    [ "$tool:$count" != ed25519-keygen:0 ] || continue
    [ "$count" -eq 1 ] || die "$asset must contain exactly one $tool"
    tar -tvzf "$fetched" "$member" > "$work/type" || die "could not inspect $tool in $asset"
    awk 'NR==1 && substr($0,1,1)=="-" {regular=1} END {exit !(NR==1 && regular)}' "$work/type" ||
      die "$tool must be a regular file in $asset"
    tar -xOzf "$fetched" "$member" > "$work/bin/$tool" || die "could not read $tool in $asset"
  else
    member=usr/local/mavergreen/ed25519/bin/$tool
    candidate=$work/volume/$member
    if [ "$tool" = ed25519-keygen ] && [ ! -e "$candidate" ] && [ ! -L "$candidate" ];then continue;fi
    shipyard_standalone_real_parents "$work/volume" "$member" &&
      [ -f "$candidate" ] && [ ! -L "$candidate" ] || die "$tool must be a regular file in $asset"
    cp "$candidate" "$work/bin/$tool" || die "could not copy $tool from $asset"
  fi
  [ -s "$work/bin/$tool" ] || die "$tool is empty in $asset"
  chmod 755 "$work/bin/$tool" || die "could not make $tool executable"
done
rm -rf "$work/download" "$work/volume"
rm -f "$work/members" "$work/type"
finished=yes
printf '%s\n' "$work/bin"
