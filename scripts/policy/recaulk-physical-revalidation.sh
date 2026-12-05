#!/bin/sh
# platform: host-agnostic -- refuses execution outside native Intel Mavericks.
# spec: tests/policy-physical-revalidation-test.sh -- use the two existing package-bound probes on an independently identified physical machine.
set -eu
LC_ALL=C; PATH=/usr/bin:/bin:/usr/sbin:/sbin; export LC_ALL PATH
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'recaulk-physical-revalidation: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
[ "$#" = 5 ] && [ "$3" = --confirmed-physical-model ] ||
  blocked 'usage: recaulk-physical-revalidation.sh PACKAGE EXPECTED_SHA256 --confirmed-physical-model MODEL NEW_REPORT'
package=$1; expected=$2; confirmed=$4; out=$5
case "$expected" in ''|*[!0-9a-f]*)blocked 'invalid package SHA-256';;esac
[ "${#expected}" = 64 ] || blocked 'invalid package SHA-256'
case "$confirmed" in ''|*[!A-Za-z0-9,._-]*)blocked 'invalid operator-confirmed model';;esac
[ -f "$package" ] && [ ! -L "$package" ] || blocked 'select a regular Recaulk package'
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
out=$parent/$(basename "$out")
os=$(uname -s) && kernel=$(uname -r) && process=$(uname -m) || blocked 'cannot identify the execution host'
[ "$os" = Darwin ] || blocked 'requires native Mavericks'
# platform: guarded macOS-only call -- use Darwin's measured system version on the observer host.
version=$(/usr/bin/sw_vers -productVersion) || blocked 'cannot measure the Darwin version'
hardware=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$here/../lib/host-arch.sh"; mavergreen_host_arch) ||
  blocked 'cannot identify native hardware architecture'
sh "$here/mavericks-runtime-host.sh" "$os" "$version" "$kernel" "$process" "$hardware" || blocked 'requires native Mavericks'
model=$(/usr/sbin/sysctl -n hw.model) || blocked 'cannot measure the hardware model'
[ "$model" = "$confirmed" ] || blocked 'observed model differs from operator confirmation'

w=$(mktemp -d "$parent/.physical-revalidation.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
cat < "$package" > "$w/package.pkg" || blocked 'cannot freeze the selected package'
[ "$(digest "$w/package.pkg")" = "$expected" ] || blocked 'selected package SHA-256 differs'

validate_probe() {
  sh "$here/format.sh" validate "$1" && awk -F '\t' -v expected="$expected" -v rule="$2" \
    -v first="$3" -v second="$4" -v status="$5" -v version="$version" -v kernel="$kernel" '
    $1=="identity" && $2=="package-sha256" && $3==expected {package++}
    $1=="identity" && $2=="product" && $3=="recaulk" {product++}
    $1=="identity" && $2=="runtime-os-version" && $3==version {os++}
    $1=="identity" && $2=="runtime-kernel" && $3==kernel {host++}
    $1=="result" {
      if($2!=rule || ($4!=first && $4!=second) || seen[$4]++)bad=1
      if($3=="fail")fail=1
      else if($3!="pass")bad=1
    }
    END{exit bad || !seen[first] || !seen[second] || fail!=status || package!=1 || product!=1 || os!=1 || host!=1}
  ' "$1"
}
backfill=0
sh "$here/recaulk-backfill-behavior.sh" "$w/package.pkg" "$expected" "$w/backfill.tsv" || backfill=$?
[ "$backfill" -le 1 ] && validate_probe "$w/backfill.tsv" backfill-api-behavior static dylib "$backfill" ||
  blocked 'the linked library probe did not produce complete evidence'
bins=0
sh "$here/target-bin-evidence.sh" observe "$w/package.pkg" "$expected" "$w/bin.tsv" || bins=$?
[ "$bins" -le 1 ] && validate_probe "$w/bin.tsv" target-executables bin/recaulk-config bin/recaulk-materialize "$bins" ||
  blocked 'the executable probe did not produce complete evidence'
cmp -s "$package" "$w/package.pkg" || blocked 'the selected package changed during revalidation'

status=0;verdict=pass;next=-
if [ "$backfill" = 1 ] || [ "$bins" = 1 ];then
  status=1;verdict=fail;next='inspect the named probe failures'
fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tpackage-sha256\t%s\n' "$expected"
  printf 'identity\tphysical-model-confirmed-by-operator\t%s\nidentity\truntime-model-observed\t%s\n' "$confirmed" "$model"
  printf 'identity\truntime-os\t%s\nidentity\truntime-os-version\t%s\nidentity\truntime-kernel\t%s\n' "$os" "$version" "$kernel"
  printf 'identity\truntime-process-arch\t%s\nidentity\truntime-hardware-arch\t%s\n' "$process" "$hardware"
  for probe in backfill bin;do
    receipt_sha=$(digest "$w/$probe.tsv") || blocked "cannot digest the $probe receipt"
    printf 'identity\t%s-receipt-sha256\t%s\n' "$probe" "$receipt_sha"
    awk -F '\t' -v prefix="$probe-" 'BEGIN{OFS="\t"} $1=="identity"{$2=prefix $2;print} $1=="result"{print}' "$w/$probe.tsv"
  done
  printf 'result\ttarget-revalidation\t%s\trecaulk-package\tobserved both packaged executable versions and linked library probes\t%s\n' "$verdict" "$next"
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the combined revalidation report'
pending=$(mktemp "$out.pending.XXXXXX") || blocked 'cannot stage the new report'
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the new report'
exit "$status"
