#!/bin/sh
# platform: host-agnostic
# usage: maintainer-test-verify.sh --root ROOT --previous COMMIT|none --version TAG --mavericks TSV --modern-mac TSV
# spec: tests/policy-maintainer-verify-test.sh -- compare both on-box reports to one source-bound plan.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 10 ] && [ "$1" = --root ] && [ "$3" = --previous ] && [ "$5" = --version ] &&
 [ "$7" = --mavericks ] && [ "$9" = --modern-mac ] || exit 2
root=$(sh "$SELF/repository-root.sh" "$2") || exit 2
previous=$4;tag=$6
fail() { printf 'maintainer-test-verify: %s\n' "$1" >&2;exit 2; }
printf '%s\n' "$tag" | awk 'NR==1 && /^v[0-9]+[.][0-9]+[.][0-9]+$/ {ok=1} END{exit NR!=1 || !ok}' ||
 fail 'use an exact Shipyard release tag'
tag_commit() { sh "$SELF/git-read.sh" "$root" rev-parse --verify "refs/tags/$tag^{commit}"; }
release=$(tag_commit) || fail 'the exact release tag is unavailable'
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-test-verify.XXXXXX")
trap 'rm -rf "$w"' EXIT
status=0
sh "$SELF/maintainer-test-plan.sh" --root "$root" --previous "$previous" --release "$release" --out "$w/plan" || status=$?
[ "$status" = 1 ] || fail 'the release range must have a complete plan requiring on-box tests'
hash() { shasum -a 256 < "$1" > "$w/hash" || return 2;read -r digest rest < "$w/hash" || return 2;printf '%s\n' "$digest"; }
plan_sha=$(hash "$w/plan")
printf 'schema\tshipyard-policy/v1\nidentity\tscope\tverified-maintainer-tests\nidentity\texecution-authority\tnone\nidentity\trelease-commit\t%s\nidentity\trelease-tag\t%s\nidentity\tplan-sha256\t%s\n' \
 "$release" "$tag" "$plan_sha" > "$w/report"
status=0
verify() {
 box=$1;file=$2
 [ -f "$file" ] && cp "$file" "$w/input" || fail "cannot read the $box report"
 sh "$SELF/format.sh" validate "$w/input" || fail "malformed $box report"
 box_status=0
 awk -F '\t' -v box="$box" -v plan_sha="$plan_sha" -v release="$release" -v tag="$tag" '
  function hash(value) {return length(value)==64 && value~/^[0-9a-f]+$/}
  BEGIN{
   split("scope execution-authority release-commit release-tag box os-version hardware-arch plan-sha256 receipt-sha256 test-log-sha256",fields," ")
   for(i in fields)required[fields[i]]=1
  }
  FILENAME==ARGV[1] {
   if($1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="blocked" && index($4,box ":")==1)
    expected[$4]=1
   next
  }
  $1=="schema" || $1=="end" {next}
  $1=="identity" {
   if(!($2 in required) || $2 in identity)bad=1
   identity[$2]=$3
   next
  }
  $1=="result" {
   if($2!="shipyard-maintainer-host-tests" || $3!~/^(pass|fail)$/ || !($4 in expected) || seen[$4]++)bad=1
   rows[++n]=$0
   if($3=="fail")failed=1
   next
  }
  {bad=1}
  END {
   for(key in required)if(!(key in identity))bad=1
   for(key in expected)if(seen[key]!=1)bad=1
   version=identity["os-version"];arch=identity["hardware-arch"]
   if(box=="10.9")host_ok=(version~/^10[.]9([.][0-9]+)?$/ && arch=="x86_64")
   else host_ok=(version~/^[0-9]+([.][0-9]+)*$/ && version+0>=11 && arch~/^(arm64|x86_64)$/)
   if(bad || !n || !host_ok || identity["scope"]!="maintainer-test-result" || identity["execution-authority"]!="none" ||
      identity["release-commit"]!=release || identity["release-tag"]!=tag || identity["box"]!=box ||
      identity["plan-sha256"]!=plan_sha || !hash(identity["receipt-sha256"]) || !hash(identity["test-log-sha256"]))
    exit 2
   for(i=1;i<=n;i++)print rows[i]
   exit failed+0
  }
 ' "$w/plan" "$w/input" > "$w/results" || box_status=$?
 case "$box_status" in
  0);;1)status=1;;
  *)fail "$box report does not match the exact release, host and complete suite set";;
 esac
 printf 'identity\t%s-report-sha256\t%s\n' "$box" "$(hash "$w/input")" >> "$w/report"
 cat "$w/results" >> "$w/report"
}
verify 10.9 "$8"
verify golden-gate "${10}"
[ "$(tag_commit)" = "$release" ] || fail 'the release tag changed during verification'
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
