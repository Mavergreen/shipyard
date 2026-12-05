#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-host-update-eligibility-test.sh -- verify the exact released artifact for a supplied controller's own host.
set -eu
LC_ALL=C; export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$here/../mavericks_fetch.sh"
[ "$#" = 3 ] || { printf 'usage: host-update-eligibility.sh review|local PROPOSAL EVIDENCE_DIR\n' >&2; exit 2; }
mode=$1; proposal=$2; evidence=$3
case "$mode" in review|local);; *) exit 2;; esac
[ -f "$proposal" ] && [ ! -L "$proposal" ] && [ -d "$evidence" ] || exit 2
evidence=$(CDPATH='' cd "$evidence" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/host-update-eligibility.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$proposal" > "$w/proposal" || exit 2
sh "$here/format.sh" validate "$w/proposal" || exit 2
awk -F '\t' '
 NR==1 || $1=="end" {next}
 $1!="identity" || seen[$2]++ {bad=1;next}
 {v[$2]=$3;n++}
 END {
  role=v["session-role"];source=v["session-host"];dest=v["install-host"]
  os=v["operating-system"];arch=v["host-arch"];tag=v["release-tag"];rev=v["release-revision"]
  if(bad || n!=7 || role!~/^(controller|subagent)$/ || source!~/^[a-zA-Z0-9][a-zA-Z0-9._-]*$/ ||
     dest!~/^[a-zA-Z0-9][a-zA-Z0-9._-]*$/ || os!~/^(Darwin|Linux)$/ || arch!~/^(x86_64|arm64)$/ ||
     tag!~/^v[0-9]+[.][0-9]+[.][0-9]+$/ || rev~/[^0-9a-f]/ || length(rev)!=40)exit 2
  print role,source,dest,os,arch,tag,rev
 }' "$w/proposal" > "$w/context" || exit 2
read -r role source dest os arch tag revision < "$w/context" || exit 2
digest() { sum=$(shasum -a 256 < "$1") || return 2; printf '%s\n' "${sum%% *}"; }
proposal_sha=$(digest "$w/proposal") || exit 2
method=-; asset=-; release_id=-; asset_sha=-
report() {
  verdict=$1; reason=$2; fix=$3
  {
    printf 'schema\tshipyard-policy/v1\nidentity\tscope\tshipyard-host-update-eligibility\nidentity\texecution-authority\tnone\n'
    printf 'identity\tsession-provenance\tcaller-trusted\nidentity\treview-mode\t%s\nidentity\tproposal-sha256\t%s\n' "$mode" "$proposal_sha"
    printf 'identity\tinstall-host\t%s\nidentity\tinstallation-method\t%s\n' "$dest" "$method"
    printf 'identity\trelease-tag\t%s\nidentity\trelease-revision\t%s\nidentity\trelease-id\t%s\n' "$tag" "$revision" "$release_id"
    printf 'identity\trelease-asset\t%s\nidentity\trelease-asset-sha256\t%s\n' "$asset" "$asset_sha"
    printf 'result\thost-update-permission\t%s\t%s\t%s\t%s\nend\t13\n' "$verdict" "$dest" "$reason" "$fix"
  } > "$w/report"
  sh "$here/format.sh" validate "$w/report" || exit 2
  cat "$w/report"
  case "$verdict" in pass)exit 0;; fail)exit 1;; *)exit 2;;esac
}
[ "$role" = controller ] || report fail 'a subagent must ask its controller to handle a host update' 'return the proposal to the controller'
[ "$source" = "$dest" ] || report fail 'the standing scope covers a controller session on its own host' 'use a controller session on the destination host'
if [ "$mode" = local ];then
  observed_os=$(uname -s) && observed_host=$(uname -n) &&
    observed_arch=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$here/../lib/host-arch.sh"; mavergreen_host_arch) ||
    report blocked 'cannot identify this host' 'supply the operative controller host'
  [ "$observed_os:$observed_host:$observed_arch" = "$os:$dest:$arch" ] ||
    report fail 'the proposed destination differs from the observed local host' 'check the controller host name, system and hardware'
fi
case "$os:$arch" in
  Darwin:*) method=noninteractive-macos-installer;asset=mavericks-shipyard-${tag#v}.pkg;;
  Linux:x86_64) method=linux-release-archive;asset=shipyard-$tag-linux-x86_64.tar.gz;;
  *) report blocked 'this platform has no supported Shipyard update archive route' 'supply a verified released archive supported by Shipyard';;
esac
release_bad() { report blocked "$1" 'supply the exact public release metadata, tag, SHA256SUMS and selected asset'; }
for name in release.json ref.json SHA256SUMS "$asset"; do
  [ -f "$evidence/$name" ] && [ ! -L "$evidence/$name" ] ||
    release_bad "missing physical release evidence for $name"
done
for kind in release ref; do
  cp "$evidence/$kind.json" "$w/$kind.json" &&
    sh "$here/structured/read.sh" read-json "$w/$kind.json" --out "$w/$kind" ||
    release_bad "cannot read the public $kind metadata"
done
awk -F '\t' '$1=="scalar" && $2=="$/prerelease" && $3=="boolean" && $4=="false" {n++} END{exit n!=1}' "$w/release" ||
  release_bad 'update requires a stable published Shipyard release'
awk -v repository=Mavergreen/shipyard -v tag="$tag" -v expected="$revision" -v asset="$asset" \
  -f "$here/historical-package-release.awk" "$w/release" "$w/ref" > "$w/published" ||
  release_bad 'published Shipyard release or asset identity differs'
tab=$(printf '\t')
IFS="$tab" read -r release_id released_revision sums_sha expected_sha < "$w/published" || exit 2
cp "$evidence/SHA256SUMS" "$w/SHA256SUMS" || exit 2
[ "$(digest "$w/SHA256SUMS")" = "$sums_sha" ] &&
  [ "$(shipyard_checksum_entry "$w/SHA256SUMS" "$asset")" = "$expected_sha" ] &&
  [ "$(digest "$evidence/$asset")" = "$expected_sha" ] ||
  release_bad 'release checksums do not bind the selected artifact bytes'
cmp -s "$proposal" "$w/proposal" || release_bad 'the controller proposal changed during verification'
for name in release.json ref.json SHA256SUMS;do
  cmp -s "$evidence/$name" "$w/$name" || release_bad "the retained $name changed during verification"
done
asset_sha=$expected_sha
report pass 'the supplied same-host controller proposal matches verified published Shipyard bytes' 'observe the caller execution permissions before updating'
