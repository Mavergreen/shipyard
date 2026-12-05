#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ca-bundle-package-test.sh -- bind the fixed CA trust path and package ownership to the actual payload.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
trust_index=0
if [ "${1-}" = --trust-index ];then trust_index=1;shift;fi
[ "$#" = 1 ] && [ -f "$1" ] && [ ! -L "$1" ] || exit 2
reader=$SELF/pkg_read.sh
w=$(mktemp -d "${TMPDIR:-/tmp}/ca-bundle-package.XXXXXX");trap 'rm -rf "$w"' EXIT
fail() { printf 'ca-bundle-package: %s\n' "$1" >&2;exit 1; }
blocked() { printf 'ca-bundle-package: %s\n' "$1" >&2;exit 2; }
prefix=/usr/local/mavergreen/ca-certs
bundle=$prefix/etc/openssl/certs/ca-certificates.crt
pristine=$prefix/share/ca-certs/ca-certificates.crt
index=$prefix/share/ca-certs/ca-certificates.sha1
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
awk -F '\t' -v installed="${location%/}" -v prefix="$prefix" -v bundle="$bundle" -v pristine="$pristine" -v index_path="$index" -v indexed="$trust_index" '
 {
  if(NF!=4 || $2!~/^[0-7]+$/ || $3!~/^[0-9]+$/ || $4!~/^[0-9]+$/){bad=1;next}
  member=$1;sub(/^[.]\//,"",member)
  path=installed (member=="." || member=="" ? "" : "/" member)
  if(path!=prefix && index(path,prefix "/")!=1)next
  if($3!=0 || $4!=0 || ($2!~/^12/ && substr($2,length($2)-1)~/[2367]/)) {
   print "ca-bundle-package: CA payload is not root-owned and write-protected at " path > "/dev/stderr"
   invalid=1
  }
  if($2~/^10[0-7][0-7][0-7][0-7]$/) {
   if(path==bundle)bundles++
   if(path==pristine)pristine_copies++
   if(path==index_path)indices++
  }
 }
 END {
  if(bad)exit 2
  if(invalid || bundles!=1 || (indexed && (pristine_copies!=1 || indices!=1)))exit 1
 }
' "$w/members" || rc=$?
case "$rc" in
 0);;
 1)if [ "$trust_index" = 1 ];then
    fail 'the registered CA component must own the fixed CA bundle path, pristine copy and trust index'
   fi
   fail 'the registered CA component must own the fixed CA bundle path';;
 *)blocked 'the CA component ownership records are malformed';;
esac
rule=ca-bundle-package
message='registered component supplies the fixed root-owned CA bundle'
count=5
if [ "$trust_index" = 1 ];then
 for entry in "$pristine" "$index";do
  [ -f "$w/volume$entry" ] && [ ! -L "$w/volume$entry" ] && [ -s "$w/volume$entry" ] ||
   fail 'the CA trust inputs must be nonempty regular files'
 done
 cmp -s "$w/volume$pristine" "$w/volume$bundle" || fail 'the initial CA bundle differs from the pristine copy'
 command -v openssl >/dev/null 2>&1 || blocked 'OpenSSL is required to read the indexed certificates'
 mkdir "$w/certificates"
 # spec: tests/policy-ca-bundle-package-test.sh -- each index row governs the corresponding certificate in payload order.
 awk -v d="$w/certificates" '
  /^-----BEGIN CERTIFICATE-----$/ {
   if(open || n>=999999)exit 1
   open=1;certificate=sprintf("%s/%06d.pem",d,++n)
  }
  open {print > certificate}
  /^-----END CERTIFICATE-----$/ {
   if(!open)exit 1
   close(certificate);open=0;trailing=0;next
  }
  !open {
   if($0!~/^[[:space:]]*(#.*)?$/)exit 1
   trailing=1
  }
  END{if(!n || open || trailing)exit 1}
 ' "$w/volume$pristine" || fail 'the pristine CA bundle is not a complete PEM certificate sequence'
 : > "$w/fingerprints"
 for cert in "$w/certificates/"*.pem;do
  openssl x509 -in "$cert" -noout -sha1 -fingerprint > "$w/fingerprint" ||
   fail 'OpenSSL could not read an indexed CA certificate'
  awk '
   {sub(/^[^=]*=/,"");gsub(/:/,"");value=toupper($0);last=value}
   END{if(NR!=1 || length(last)!=40 || last~/[^0-9A-F]/)exit 1;print last}
  ' "$w/fingerprint" >> "$w/fingerprints" || blocked 'OpenSSL did not return a complete certificate fingerprint'
 done
 cmp -s "$w/fingerprints" "$w/volume$index" || fail 'trust index fingerprints are not in the shipped certificate order'
 rule=ca-trust-contract
 message='registered component supplies the fixed root-owned CA bundle and its ordered trust index'
 count=6
fi
hash() {
 shasum -a 256 < "$1" > "$w/hash" && read -r digest remainder < "$w/hash" || return 2
 printf '%s\n' "$digest"
}
package_sha=$(hash "$w/payload.pkg")
bundle_sha=$(hash "$w/volume$bundle")
if [ "$trust_index" = 1 ];then index_sha=$(hash "$w/volume$index");fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\t%s\nidentity\texecution-authority\tnone\n' "$rule"
 printf 'identity\tartifact-sha256\t%s\nidentity\tbundle-sha256\t%s\n' "$package_sha" "$bundle_sha"
 if [ "$trust_index" = 1 ];then printf 'identity\ttrust-index-sha256\t%s\n' "$index_sha";fi
 printf 'result\t%s\tpass\t%s\t%s\t-\nend\t%s\n' "$rule" "$bundle" "$message" "$count"
} > "$w/report"
sh "$SELF/policy/format.sh" validate "$w/report"
cat "$w/report"
