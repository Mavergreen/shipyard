#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fetched-source-test.sh -- replay a tracked archive pin offline and bind the exact consumed tree to its checkout ownership.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scope=
if [ "${1:-}" = unmodified-macports-ingredient ];then scope=$1;shift;fi
root=;pin=;method=;archive=;tree=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in --root)root=$2;;--pin)pin=$2;;--method)method=$2;;--archive)archive=$2;;--tree)tree=$2;;*)exit 2;;esac
 shift 2
done
if [ -n "$scope" ];then
 [ -z "$pin" ] && [ -z "$method" ] || exit 2
 pin=components/macports-legacy-support/version
 method=github-tarball
fi
[ -d "$root" ] && [ -n "$pin" ] && [ -n "$archive" ] && [ -n "$tree" ] || exit 2
case "$method" in github-tarball|release-archive);;*)exit 2;;esac
root=$(sh "$SELF/policy/repository-root.sh" "$root")
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-fetched-source.XXXXXX");trap 'rm -rf "$w"' EXIT
tab=$(printf '\t');status=0
field() { printf '%s' "$1" | sh "$SELF/policy/format.sh" encode; }
result() {
 if [ -n "$scope" ];then
  [ "$1" = source-verified ] || return 0
  set -- shared-fix-ownership "$2" "$3" "$4" "$5"
 fi
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$(field "$3")" "$(field "$4")" "$(field "$5")" >> "$w/results"
 case "$2" in blocked)status=2;;fail)if [ "$status" = 0 ];then status=1;fi;;esac
}
unavailable() {
 result source-verified blocked "$pin" "$1" 'supply the tracked pin, retained original archive and consumed source tree'
 result source-not-vendored blocked "$tree" 'the consumed source could not be bound to the verified archive' 'restore the exact fetched source and its checkout inputs'
}
ownership() {
 ownership=generated
 case "$tree/" in
  "$root/")ownership=tracked;;
  "$root/"*)
   relative=${tree#"$root"/};subject=$(field "$relative");prefix=$(field "$relative/")
   if awk -F '\t' -v subject="$subject" -v prefix="$prefix" '$1=="subject" && $7=="tracked" && ($2==subject || index($2,prefix)==1) {found=1} END{exit !found}' "$w/snapshot";then
    ownership=tracked
    if ! sh "$SELF/policy/source-scope.sh" "$root" "$w/snapshot" --list-verified > "$w/verified";then ownership=unknown
    elif awk -v tree="$relative/" 'NF>1 {sub(/ [^ ]+$/,"");if(index(tree,$0 "/")==1)found=1} END{exit !found}' "$w/verified";then
     ownership=declared-vendor
    fi
   fi;;
 esac
}
observe() {
 if [ ! -d "$tree" ] || [ -L "${tree%/}" ] || [ ! -f "$archive" ] || [ ! -r "$archive" ] || [ -L "$archive" ];then
  unavailable 'the archive or source tree is unavailable as a regular input';return
 fi
 tree=$(CDPATH='' cd "$tree" && pwd -P) || return 2
 parser=$method
 if [ "$method" = github-tarball ];then parser=component-tarball;fi
 if ! sh "$SELF/policy/freeze-input.sh" "$root" "$w/snapshot" "$(field "$pin")" "$w/pin" ||
    ! sh "$SELF/policy/source-inputs.sh" pin "$w/pin" "$parser" > "$w/fields";then
  unavailable 'the declared source pin is not a supported tracked archive pin';return
 fi
 IFS="$tab" read -r location version commit sha < "$w/fields" || return 2
 if [ -n "$scope" ];then
  case "$location" in
   https://github.com/macports/macports-legacy-support|https://github.com/macports/macports-legacy-support.git);;
   *)unavailable 'the tracked component pin does not identify the official MacPorts upstream';return;;
  esac
 fi
 case "$method" in
  github-tarball)set -- "$location" "$commit" "$sha";;
  release-archive)set -- --release-archive "$location" "$version" "$sha" "$commit";;
 esac
 fetch_status=0
 sh "$SELF/fetch_pinned_source.sh" --local-archive "$archive" "$@" "$w/reference" > "$w/fetch" 2> "$w/fetch-error" || fetch_status=$?
 case "$fetch_status" in
  0);;
  1)
   result source-verified fail "$pin" 'the retained archive does not verify and extract at the declared pin' 'retain the exact source archive selected by the tracked pin'
   result source-not-vendored blocked "$tree" 'the archive did not prove the consumed tree' 'verify the original archive first'
   return;;
  *)unavailable 'the exact archive could not be inspected';return;;
 esac
 ownership || return 2
 if [ "$ownership" = declared-vendor ] && [ ! -e "$tree/.mavergreen-source" ] && [ ! -L "$tree/.mavergreen-source" ];then
  rm "$w/reference/.mavergreen-source"
 elif [ "$method" = github-tarball ] && [ -f "$tree/.mavergreen-source" ] && [ ! -L "$tree/.mavergreen-source" ];then
  case "$location" in *.git)alternate=${location%.git};;*)alternate=$location.git;;esac
  printf '%s %s %s\n' "$alternate" "$commit" "$sha" > "$w/alternate-marker"
  if cmp -s "$w/alternate-marker" "$tree/.mavergreen-source";then cp "$w/alternate-marker" "$w/reference/.mavergreen-source";fi
 fi
 actual=$(sh "$SELF/policy/tree-digest.sh" "$tree") && expected=$(sh "$SELF/policy/tree-digest.sh" "$w/reference") || {
  unavailable 'the consumed or freshly extracted source tree cannot be read';return
 }
 if [ "$actual" != "$expected" ];then
  result source-verified fail "$tree" 'the consumed tree differs from the archive verified against the tracked pin' 'verify the fresh upstream source before applying local patches'
  result source-not-vendored blocked "$tree" 'the consumed source differs from the verified archive' 'bind the actual fresh upstream tree'
  return
 fi
 if ! sh "$SELF/policy/snapshot.sh" --root "$root" --out "$w/current" || ! cmp -s "$w/snapshot" "$w/current" ||
    ! repeated=$(sh "$SELF/policy/tree-digest.sh" "$tree") || [ "$actual" != "$repeated" ];then
  unavailable 'the checkout or consumed source changed during inspection';return
 fi
 shasum -a 256 < "$w/snapshot" > "$w/hash" || return 2
 read -r snapshot_hash rest < "$w/hash"
 shasum -a 256 < "$w/pin" > "$w/hash" || return 2
 read -r pin_hash rest < "$w/hash"
 {
  printf 'identity\tsource-snapshot-sha256\t%s\nidentity\tsource-pin-sha256\t%s\n' "$snapshot_hash" "$pin_hash"
  printf 'identity\tarchive-sha256\t%s\nidentity\tconsumed-source-sha256\t%s\n' "$sha" "$actual"
  case "$method" in
   github-tarball)printf 'identity\tsource-repository\t%s\nidentity\tsource-commit\t%s\n' "$(field "$location")" "$commit";;
   release-archive)printf 'identity\tsource-archive-url\t%s\nidentity\tsource-release\t%s\n' "$(field "$location")" "$version";;
  esac
 } >> "$w/identities"
 result source-verified pass "$pin" 'the consumed source matches a fresh extraction of the tracked SHA-256-pinned archive' -
 case "$ownership" in
  generated)result source-not-vendored pass "$tree" 'the verified fetched source path has no tracked checkout files' -;;
  declared-vendor)result source-not-vendored exempt-with-record "$tree" 'the tracked source has a verified immutable vendored declaration and component pin' 'revisit when the upstream tree needs a local edit';;
  tracked)result source-not-vendored fail "$tree" 'the verified source is consumed from tracked checkout files' 'fetch into the generated source tree or record a valid immutable vendored exception';;
  unknown)result source-not-vendored blocked "$tree" 'the consumed tracked tree has unresolved vendored ownership' 'provide a verifiable tracked vendored declaration and component pin';;
 esac
}
: > "$w/results";: > "$w/identities"
if ! sh "$SELF/policy/snapshot.sh" --root "$root" --out "$w/snapshot" || ! observe;then
 : > "$w/results";: > "$w/identities";status=0
 unavailable 'the checkout, source pin or source tree cannot be verified'
fi
if [ -n "$scope" ];then
 printf 'identity\tscope\t%s\nidentity\texecution-authority\tnone\n' "$scope" >> "$w/identities"
fi
printf 'schema\tshipyard-policy/v1\n'
cat "$w/identities" "$w/results"
printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/identities" "$w/results")"
exit "$status"
