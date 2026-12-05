#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-host-parity-report-test.sh -- require exact source and complete suite coverage in each host report.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=$(CDPATH='' cd "$SELF/../.." && pwd -P)
profile=enforcement;linux=;mavericks=;modern=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in
  --profile)profile=$2;;--linux)linux=$2;;--mavericks)mavericks=$2;;--modern-mac)modern=$2;;*)exit 2;;
 esac
 shift 2
done
case "$profile" in
 foundation)profile_id=policy-host-verification/v1;;
 enforcement)profile_id=policy-host-enforcement/v2;;
 *)exit 2;;
esac
fail() { printf 'host-parity-report: %s\n' "$1" >&2;exit 2; }
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-host-parity.XXXXXX");trap 'rm -rf "$w"' EXIT
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
hash() { shasum -a 256 < "$1" > "$w/hash";read -r digest rest < "$w/hash";printf '%s\n' "$digest"; }
clean() {
 git_read status --porcelain --untracked-files=normal > "$w/status" && [ ! -s "$w/status" ]
}
clean || fail 'use an unchanged checkout of the reported source'
revision=$(git_read rev-parse --verify HEAD) || exit 2
tree=$(git_read rev-parse --verify 'HEAD^{tree}') || exit 2
registry=$(hash "$SELF/registry.tsv")
code=$(sh "$SELF/code-digest.sh") || exit 2
sh "$SELF/../verify-policy-host.sh" --list --profile "$profile" > "$w/catalog" || exit 2
suites=$(awk 'END{print NR}' "$w/catalog")
[ "$suites" -gt 0 ] || exit 2
verify_report() {
 role=$1;input=$2
 [ -n "$input" ] || fail "missing $role report"
 case "$input" in /*);;*)input=$PWD/$input;;esac
 [ -f "$input" ] && cp "$input" "$w/input" || fail "cannot read the $role report"
 sh "$SELF/format.sh" validate "$w/input" || fail "malformed $role report"
 : > "$w/suite-details"
 awk -F '\t' -v host="$role" -v profile="$profile_id" -v head="$revision" -v tree="$tree" \
   -v registry="$registry" -v code="$code" -v details="$w/suite-details" '
  BEGIN {
   split("profile commit tree registry-sha256 policy-code-sha256 os os-version kernel process-arch hardware-arch",fields," ")
   for(i=1;i<=10;i++)required[fields[i]]=1
  }
  FILENAME==ARGV[1] {suite[$1]=1;next}
  $1=="schema" || $1=="end" {next}
  $1=="identity" {
   if(!($2 in required) || $2 in identity || $3=="")bad=1
   identity[$2]=$3;next
  }
  $1=="result" {
   if(!($4 in suite) || $2!="host-" $4 || seen[$4]++ || $3!~/^(pass|fail|blocked)$/)bad=1
   count[$3]++
   if($3!="pass") {
    failed[$4]=$3;observation[$4]=$5;remedy[$4]=$6
   }
   next
  }
  {bad=1}
  END {
   for(key in required)if(!(key in identity))bad=1
   for(key in suite)if(seen[key]!=1)bad=1
   if(identity["profile"]!=profile || identity["commit"]!=head || identity["tree"]!=tree ||
      identity["registry-sha256"]!=registry || identity["policy-code-sha256"]!=code)bad=1
   os=identity["os"];version=identity["os-version"];kernel=identity["kernel"]
   process=identity["process-arch"];arch=identity["hardware-arch"]
   if(process!=arch)bad=1
   if(host=="linux")host_ok=(os=="Linux" && version==kernel && kernel~/^[0-9]+[.]/)
   else if(host=="mavericks")host_ok=(os=="Darwin" && arch=="x86_64")
   else host_ok=(os=="Darwin" && version~/^[0-9]+([.][0-9]+)*$/ && version+0>=11 &&
                kernel~/^[0-9]+([.][0-9]+)+$/ && kernel+0>=20 && arch~/^(arm64|x86_64)$/)
   if(bad || !host_ok)exit 2
   for(name in failed) {
    printf "result\thost-profile-suite\t%s\t%s/%s\t%s\t%s\n", \
      failed[name],host,name,observation[name],remedy[name] >> details
   }
   printf "%s\t%d\t%d\t%d\t%s\t%s\t%s\t%s\t%s\n", \
    (count["blocked"]?"blocked":count["fail"]?"fail":"pass"),count["pass"],count["fail"],count["blocked"], \
    os,version,kernel,process,arch
  }
 ' "$w/catalog" "$w/input" > "$w/verdict" ||
  fail "$role report has a mismatched source, host or complete suite catalog"
 report_hash=$(hash "$w/input")
 IFS="$(printf '\t')" read -r verdict passes failures blocked os version kernel process arch < "$w/verdict" || exit 2
 if [ "$role" = mavericks ];then
  sh "$SELF/mavericks-runtime-host.sh" "$os" "$version" "$kernel" "$process" "$arch" ||
   fail 'mavericks report has a mismatched OS, kernel, or native hardware'
 fi
 printf 'identity\t%s-report-sha256\t%s\n' "$role" "$report_hash" >> "$w/report"
 printf 'result\thost-profile-parity\t%s\t%s\t%d passed, %d failed, %d blocked\t-\n' \
  "$verdict" "$role" "$passes" "$failures" "$blocked" >> "$w/report"
 LC_ALL=C sort -t "$(printf '\t')" -k4,4 "$w/suite-details" >> "$w/report"
 case "$verdict" in blocked)status=2;;fail)[ "$status" = 2 ] || status=1;;esac
}
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tpolicy-host-parity\nidentity\texecution-authority\tnone\n'
 printf 'identity\tprofile\t%s\nidentity\tcommit\t%s\nidentity\ttree\t%s\n' "$profile_id" "$revision" "$tree"
 printf 'identity\tregistry-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\nidentity\tsuites\t%s\n' "$registry" "$code" "$suites"
} > "$w/report"
status=0
verify_report linux "$linux"
verify_report mavericks "$mavericks"
verify_report modern-mac "$modern"
clean && [ "$(git_read rev-parse --verify HEAD)" = "$revision" ] &&
 [ "$(hash "$SELF/registry.tsv")" = "$registry" ] && [ "$(sh "$SELF/code-digest.sh")" = "$code" ] ||
 fail 'the checkout changed during host report verification'
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report"
cat "$w/report"
exit "$status"
