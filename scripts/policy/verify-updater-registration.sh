#!/bin/sh
# platform: host-agnostic -- replay caller-trusted native lookup measurements without opening an app.
# spec: tests/policy-updater-registration-test.sh -- check the retained receipt identity and the exact registered product path.
set -eu
LC_ALL=C; export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
blocked() { printf 'verify-updater-registration: %s\n' "$1" >&2; exit 2; }
[ "$#" = 3 ] || blocked 'use PRODUCT RECEIPT EXPECTED_SHA256'
product=$1; receipt=$2; expected=$3
[ -f "$receipt" ] && [ ! -L "$receipt" ] || blocked 'select a physical lookup receipt'
case "$expected" in ''|*[!a-f0-9]*) blocked 'invalid expected receipt SHA-256';; esac
[ "${#expected}" = 64 ] || blocked 'invalid expected receipt SHA-256'
identifier=$(sh "$scripts/product-name.sh" identifier "$product") || blocked 'unknown registered product'
bundle=$(sh "$scripts/product-name.sh" updater-bundle-id "$product") || blocked 'cannot read the registered bundle identity'
relative=$(sh "$scripts/product-name.sh" updater-app "$product") || blocked 'cannot read the registered updater path'
label=$(sh "$scripts/product-name.sh" agent-label "$product") || blocked 'cannot read the registered agent identity'
w=$(mktemp -d "${TMPDIR:-/tmp}/verify-updater-registration.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$receipt" > "$w/receipt" && sh "$here/format.sh" validate "$w/receipt" ||
  blocked 'incomplete lookup receipt'
sha=$(shasum -a 256 < "$w/receipt") || blocked 'cannot hash the lookup receipt'
[ "${sha%% *}" = "$expected" ] || blocked 'lookup receipt differs from the selected SHA-256'
awk -F '\t' -v product="$product" -v identifier="$identifier" -v bundle="$bundle" -v path="/$relative" -v label="$label" '
  BEGIN {
    required["execution-authority"]="none"; required["lookup-mode"]="bundle-id-read-only"
    required["product"]=product; required["product-identifier"]=identifier
    required["updater-bundle-id"]=bundle; required["updater-bundle-path"]=path
    required["agent-label"]=label; required["agent-mode"]="background"
    tags="product-version runtime-os-version runtime-kernel lookup-osstatus lookup-matches-installed-path"
    split(tags,list," ");for(i in list) required[list[i]]=""
    split("manifest info executable agent",files," ")
    for(i in files) {required[files[i] "-sha256"]="";required[files[i] "-owner"]=""}
  }
  NR==1 || $1=="end" {next}
  $1=="result" {
    if(++results!=1 || $2!="updater-launchservices" || $4!=product || $3!~/^(pass|fail)$/)bad=1
    verdict=$3;next
  }
  $1!="identity" || !($2 in required) || ++seen[$2]!=1 {bad=1;next}
  {fields[$2]=$3}
  END {
    for(key in required) {
      value=fields[key]
      if(value=="" || (required[key]!="" && value!=required[key]))bad=1
      if(key~/-sha256$/ && (length(value)!=64 || value~/[^a-f0-9]/))bad=1
      if(key~/-owner$/ && value!~/^[0-9]+:[0-9]+$/)bad=1
    }
    lookup=fields["lookup-osstatus"]; matches=fields["lookup-matches-installed-path"]
    if(bad || results!=1 || lookup!~/^(0|-?[1-9][0-9]*)$/ || matches!~/^(yes|no)$/ ||
       (matches=="yes" && lookup!="0") || verdict!=(matches=="yes" ? "pass" : "fail") ||
       fields["product-version"]!~/^[A-Za-z0-9._+-]+$/)exit 2
    print fields["runtime-os-version"],fields["runtime-kernel"],verdict
  }
' "$w/receipt" > "$w/summary" || blocked 'lookup facts differ from the selected installed updater'
read -r version kernel verdict < "$w/summary"
sh "$here/mavericks-runtime-host.sh" Darwin "$version" "$kernel" x86_64 x86_64 ||
  blocked 'the receipt does not measure native Mavericks'
cmp -s "$receipt" "$w/receipt" || blocked 'the lookup receipt changed during verification'
sed '/^end[[:blank:]]/d' "$w/receipt" > "$w/report"
printf 'identity\truntime-evidence-trust\tcaller-trusted\nidentity\tlookup-receipt-sha256\t%s\n' "$expected" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report"
cat "$w/report"
[ "$verdict" = pass ]
