#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ca-bundle-package-test.sh -- bind the fixed CA trust path and package ownership to the actual payload.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ $# = 1 ] && [ -f "$1" ] && [ ! -L "$1" ] || exit 2
reader=$SELF/pkg_read.sh
w=$(mktemp -d "${TMPDIR:-/tmp}/ca-bundle-package.XXXXXX");trap 'rm -rf "$w"' EXIT
fail() { printf 'ca-bundle-package: %s\n' "$1" >&2;exit 1; }
blocked() { printf 'ca-bundle-package: %s\n' "$1" >&2;exit 2; }
prefix=/usr/local/mavergreen/ca-certs
bundle=$prefix/etc/openssl/certs/ca-certificates.crt
identifier=$(sh "$SELF/product-name.sh" identifier ca-certs) || blocked 'the registered CA component is unavailable'
cp "$1" "$w/payload.pkg" || blocked 'cannot read the package'
sh "$reader" expand "$w/payload.pkg" "$w/package" &&
 sh "$reader" facts "$w/package" > "$w/facts" ||
 blocked 'the component metadata cannot be read'
location=$(awk -v wanted="$identifier" '
 $1=="component" && $2==wanted {
  if($3=="version")components++
  if($3=="install-location"){locations++;sub(/^[^ ]+ +[^ ]+ +[^ ]+ +/,"");print}
 }
 END{exit !(components==1 && locations==1)}
' "$w/facts") || fail 'the package must contain exactly one registered CA component and its install location'
sh "$reader" volume "$w/package" "$w/volume" || blocked 'the complete installed payload cannot be measured'
[ -f "$w/volume$bundle" ] && [ ! -L "$w/volume$bundle" ] && [ -s "$w/volume$bundle" ] ||
 fail 'expected a nonempty regular file at the fixed CA bundle path'
sh "$reader" list "$w/package" "$identifier" > "$w/members" || blocked 'cannot measure ownership from the CA component payload'
rc=0
awk -F '\t' -v installed="${location%/}" -v prefix="$prefix" -v bundle="$bundle" '
 {
  if(NF!=4 || $2!~/^[0-7]+$/ || $3!~/^[0-9]+$/ || $4!~/^[0-9]+$/){bad=1;next}
  member=$1;sub(/^[.]\//,"",member)
  path=installed (member=="." || member=="" ? "" : "/" member)
  if(path!=prefix && index(path,prefix "/")!=1)next
  if($3!=0 || $4!=0 || ($2!~/^12/ && substr($2,length($2)-1)~/[2367]/)) {
   print "ca-bundle-package: CA payload is not root-owned and write-protected at " path > "/dev/stderr"
   invalid=1
  }
  if(path==bundle && $2~/^10[0-7][0-7][0-7][0-7]$/)bundles++
 }
 END{exit bad?2:(invalid || bundles!=1 ? 1 : 0)}
' "$w/members" || rc=$?
case "$rc" in
 0);;
 1)fail 'the registered CA component must own the fixed CA bundle path';;
 *)blocked 'the CA component ownership records are malformed';;
esac
hash() { shasum -a 256 < "$1" > "$w/hash";read -r digest remainder < "$w/hash";printf '%s\n' "$digest"; }
package_sha=$(hash "$w/payload.pkg")
bundle_sha=$(hash "$w/volume$bundle")
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tca-bundle-package\nidentity\texecution-authority\tnone\n'
 printf 'identity\tartifact-sha256\t%s\nidentity\tbundle-sha256\t%s\n' "$package_sha" "$bundle_sha"
 printf 'result\tca-bundle-package\tpass\t%s\tregistered component supplies the fixed root-owned CA bundle\t-\nend\t5\n' "$bundle"
} > "$w/report"
sh "$SELF/policy/format.sh" validate "$w/report"
cat "$w/report"
