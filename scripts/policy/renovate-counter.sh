#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-renovate-counter-test.sh -- compare the suffix of the actual captured pin bytes through a native RE2 reader.
#       usage: renovate-counter.sh ROOT [SNAPSHOT]
#              renovate-counter.sh --requires-go ROOT
#       Exit 1 for a missing numeric comparison and 2 for unavailable evidence.
#       Applicable regex managers need an installed Go compiler for the offline reader.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd -P)"
blocked() { printf 'renovate-counter: %s\n' "$*" >&2; exit 2; }
requires_go=0
if [ "${1:-}" = --requires-go ]; then
  requires_go=1
  shift
  [ $# = 1 ] || blocked 'usage: renovate-counter.sh --requires-go ROOT'
fi
[ $# -ge 1 ] && [ $# -le 2 ] || blocked 'usage: renovate-counter.sh ROOT [SNAPSHOT]'
root="$(CDPATH='' cd "$1" && pwd -P)" || blocked 'cannot resolve the checkout root'
w="$(mktemp -d "${TMPDIR:-/tmp}/renovate-counter.XXXXXX")"
trap 'rm -rf "$w"' EXIT
snapshot="${2:-$w/snapshot}"
if [ $# = 1 ]; then
  sh "$SELF/snapshot.sh" --root "$root" --out "$snapshot" || blocked 'complete tracked source is unavailable'
fi
sh "$SELF/format.sh" validate "$snapshot" || blocked 'invalid captured source'
verify_snapshot() {
  mode="$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")"
  case "$mode" in
    git) sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" ;;
    export) sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/after" ;;
    *) blocked 'invalid snapshot mode' ;;
  esac || blocked 'could not recheck the source snapshot'
  cmp -s "$snapshot" "$w/after" || blocked 'tracked source changed during counter inspection'
}
if ! awk -F '\t' '$1=="subject" && $2==".github/renovate.json" && $7=="tracked" {found=1} END{exit !found}' "$snapshot"; then
  if [ $# = 2 ]; then verify_snapshot; fi
  if [ "$requires_go" = 1 ]; then printf '%s\n' false; else printf '%s\n' 'no tracked canonical Renovate config'; fi
  exit 0
fi
sh "$SELF/freeze-input.sh" "$root" "$snapshot" .github/renovate.json "$w/config" ||
  blocked 'tracked Renovate configuration is unavailable or changed'
sh "$SELF/structured/read.sh" read-json "$w/config" --out "$w/model" &&
  sh "$SELF/structured/bind-source.sh" "$w/model" "$w/config" json ||
  blocked 'the native JSON reader could not verify the tracked Renovate configuration'
if ! awk -F '\t' '
  $1=="scalar" && $2~/^[$]\/customManagers\/[0-9]+\/(customType|enabled)$/ {
    split($2,path,"/")
    if(path[4]=="customType" && $3=="string" && $4=="regex")regex[path[3]]=1
    if(path[4]=="enabled" && $3=="boolean" && $4=="false")disabled[path[3]]=1
  }
  END{for(manager in regex)if(!disabled[manager])found=1}
  END{exit !found}
' "$w/model"; then
  if [ $# = 2 ]; then verify_snapshot; fi
  if [ "$requires_go" = 1 ]; then printf '%s\n' false; else printf '%s\n' 'no declared regex managers'; fi
  exit 0
fi
if [ "$requires_go" = 1 ]; then
  printf '%s\n' true
  exit 0
fi
command -v go >/dev/null 2>&1 || blocked 'a Go compiler is unavailable for the native RE2 reader'
# spec: tests/policy-renovate-counter-test.sh -- build only the trusted file with the local stdlib and native architecture.
(
 unset GOOS GOARCH GOAMD64 GOARM GOARM64 GOEXPERIMENT GOCACHEPROG
 export GOENV=off GOTOOLCHAIN=local GOPROXY=off GOSUMDB=off GO111MODULE=off GOWORK=off GOFLAGS= CGO_ENABLED=0
 exec go build -trimpath -o "$w/checker" "$SELF/renovate-counter.go"
) > "$w/compiler-log" 2>&1 || { cat "$w/compiler-log" >&2; blocked 'could not build the native RE2 reader offline'; }
awk -F '\t' '$1=="subject" && $7=="tracked" {print $2 "\t" $3 "\t" $5}' "$snapshot" > "$w/tracked"
"$w/checker" select "$w/config" "$w/tracked" > "$w/selected" || exit 2
. "$SELF/freeze-source-set.sh"
policy_freeze_source_set "$root" "$w/selected" "$w/staged" "$w/pin-snapshot" ||
  blocked 'matched tracked pin files are unavailable or changed'
status=0
"$w/checker" inspect "$w/config" "$w/staged" "$w/selected" > "$w/verdict" || status=$?
verify_snapshot
case "$status" in
  0|1) [ -s "$w/verdict" ] || blocked 'the native RE2 reader returned no verdict' ;;
  2) ;;
  *) blocked 'the native RE2 reader did not complete' ;;
esac
cat "$w/verdict"
exit "$status"
