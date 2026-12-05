#!/bin/sh
# platform: host-agnostic -- replay one reviewed release's physical-machine receipt without running its package or probes.
# spec: tests/policy-recaulk-physical-release-test.sh -- bind the selected source revision and package to the independent retained physical observations.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'verify-recaulk-physical-release: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
[ "$#" = 4 ] || blocked 'usage: verify-recaulk-physical-release.sh SOURCE_COMMIT PACKAGE PHYSICAL_RECEIPT NEW_REPORT'
commit=$1;package=$2;receipt=$3;out=$4
[ -f "$package" ] && [ ! -L "$package" ] && [ -f "$receipt" ] && [ ! -L "$receipt" ] ||
  blocked 'select a regular reviewed package and physical receipt'
version=20261201.1
asset=recaulk-$version.pkg
[ "${package##*/}" = "$asset" ] || blocked 'the package filename differs from the reviewed release asset'
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
out=$parent/$(basename "$out")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
w=$(mktemp -d "${TMPDIR:-/tmp}/recaulk-physical-release.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT

awk -F '\t' '
  function hex(value, size) {return length(value)==size && value~/^[a-f0-9]+$/}
  $1=="source-commit" {if(!hex($2,40))bad=1;commit=$2}
  $1=="package-sha256" {if(!hex($2,64))bad=1;package=$2}
  $1=="physical-report-sha256" {if(!hex($2,64))bad=1;receipt=$2}
  NF!=2 || seen[$1]++ {bad=1}
  END{if(bad || NR!=3 || !commit || !package || !receipt)exit 2;print commit,package,receipt}
' "$here/recaulk-physical-release.pins" > "$w/pins" || blocked 'cannot read the reviewed release pins'
read -r expected_commit expected_package expected_receipt < "$w/pins" || blocked 'cannot select the reviewed release pins'
[ "$commit" = "$expected_commit" ] || blocked 'the source commit differs from the reviewed release'
[ "$(digest "$package")" = "$expected_package" ] || blocked 'the package digest differs from the reviewed release'
cp "$receipt" "$w/physical" || blocked 'cannot read the supplied physical report'
[ "$(digest "$w/physical")" = "$expected_receipt" ] || blocked 'the physical receipt digest differs from the reviewed observation'
sh "$here/format.sh" validate "$w/physical" || blocked 'cannot read the completed physical observation'

awk -F '\t' -v package="$expected_package" -v version="$version" '
  function known(rule,subject) {
    return (rule=="target-revalidation" && subject=="recaulk-package") ||
      (rule=="backfill-api-behavior" && (subject=="static" || subject=="dylib")) ||
      (rule=="target-executables" && (subject=="bin/recaulk-config" || subject=="bin/recaulk-materialize"))
  }
  $1=="identity" {if(seen[$2]++)bad=1;value[$2]=$3}
  $1=="result" {if($3!="pass" || !known($2,$4) || results[$2 SUBSEP $4]++)bad=1;n++}
  END{
    if(value["execution-authority"]!="none" || value["package-sha256"]!=package)bad=1
    if(value["physical-model-confirmed-by-operator"]!="MacPro6,1" || value["runtime-model-observed"]!="MacPro6,1")bad=1
    if(value["runtime-os-version"]!="10.9.5" || value["runtime-kernel"]!="13.4.0")bad=1
    split("backfill bin",probe," ")
    for(i in probe) {
      p=probe[i]
      if(value[p "-package-sha256"]!=package || value[p "-product"]!="recaulk" || value[p "-product-version"]!=version ||
         value[p "-runtime-os-version"]!=value["runtime-os-version"] || value[p "-runtime-kernel"]!=value["runtime-kernel"])bad=1
    }
    split("runtime-os runtime-process-arch runtime-hardware-arch",host," ")
    for(i in host)if(value[host[i]]!=value["bin-" host[i]])bad=1
    if(value["bin-target-bin-recaulk-config-exit"]!="0" || value["bin-target-bin-recaulk-materialize-exit"]!="0")bad=1
    if(bad || n!=5)exit 2
    printf "%s\t%s\t%s\t%s\t%s\n", value["runtime-os"],value["runtime-os-version"],value["runtime-kernel"],value["runtime-process-arch"],value["runtime-hardware-arch"]
  }
' "$w/physical" > "$w/host" || blocked 'the physical report does not cover all reviewed release probes'
IFS=$(printf '\t') read -r os os_version kernel process hardware < "$w/host" || blocked 'cannot read the recorded host identity'
sh "$here/mavericks-runtime-host.sh" "$os" "$os_version" "$kernel" "$process" "$hardware" ||
  blocked 'the physical report lacks a native Mavericks runtime'

for probe in backfill bin;do
  case "$probe" in backfill)rule=backfill-api-behavior;;bin)rule=target-executables;;esac
  awk -F '\t' -v key="$probe" -v rule="$rule" '
    BEGIN{OFS="\t";prefix=key "-";print "schema","shipyard-policy/v1"}
    $1=="identity" && index($2,prefix)==1 && $2!=key "-receipt-sha256" {$2=substr($2,length(prefix)+1);print;n++}
    $1=="result" && $2==rule {print;n++}
    END{print "end",n}
  ' "$w/physical" > "$w/$probe"
  child_sha=$(digest "$w/$probe") || blocked "cannot hash the $probe receipt"
  recorded_sha=$(awk -F '\t' -v key="$probe-receipt-sha256" '$1=="identity" && $2==key {print $3}' "$w/physical")
  [ "$child_sha" = "$recorded_sha" ] || blocked "the embedded $probe receipt digest differs"
done
[ "$(digest "$package")" = "$expected_package" ] && cmp -s "$w/physical" "$receipt" ||
  blocked 'the package or physical report changed during review'
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tscope\treviewed-recaulk-release-revalidation\n'
  printf 'identity\trepository\tMavergreen/recaulk\nidentity\tproduct-version\t%s\nidentity\tsource-commit\t%s\n' "$version" "$commit"
  printf 'identity\tpackage-sha256\t%s\nidentity\tphysical-report-sha256\t%s\n' "$expected_package" "$expected_receipt"
  printf 'result\ttarget-revalidation\tpass\t%s\treviewed package and physical runtime probe evidence agree\t-\n' "$asset"
  printf 'end\t8\n'
} > "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the reviewed result'
pending=$(mktemp "$out.pending.XXXXXX") || blocked 'cannot stage the new report'
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the read-only review report'
