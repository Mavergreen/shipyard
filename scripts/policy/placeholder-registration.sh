#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-placeholder-registration-test.sh -- tie an explicitly declared placeholder to the reviewed icon and shared registry commits.
set -eu
LC_ALL=C;export LC_ALL
GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
usage() {
 printf '%s\n' 'usage: placeholder-registration.sh ICON_ROOT BASE HEAD ICON [REGISTRY_ROOT REGISTRY_HEAD]' >&2
 exit 2
}
[ "$#" = 4 ] || [ "$#" = 6 ] || usage
root=$1;base=$2;head=$3;icon=$4
registry_root=${5-$root};registry_ref=${6-$head}
registry=scripts/placeholder-icons.sha256
case "$icon" in /*|../*|*/../*|./*|*/./*|*//*|*\\*|*:*)usage;; *.icns);; *)usage;;esac
case "$icon" in *[![:print:]]*)usage;;esac
[ -d "$root" ] && [ -d "$registry_root" ] || usage
w=$(mktemp -d "${TMPDIR:-/tmp}/placeholder-registration.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'placeholder-registration: %s\n' "$1" >&2;exit 2; }
observe_git() { sh "$SELF/git-read.sh" "$@"; }
commit() {
 case "$2" in ''|-*)return 2;;esac
 observe_git "$1" rev-parse --verify "$2^{commit}"
}
blob() {
 observe_git "$1" ls-tree "$2" -- "$3" > "$w/tree" &&
 awk -F '\t' 'NR==1 && $1~/^100(644|755) blob [a-f0-9]+$/ {valid=1} END{exit !(NR==1 && valid)}' "$w/tree" &&
 observe_git "$1" show "$2:$3" > "$4"
}
before=$(commit "$root" "$base") && after=$(commit "$root" "$head") &&
 evidence=$(commit "$registry_root" "$registry_ref") || blocked 'cannot resolve the reviewed commits'
observe_git "$root" ancestor "$before" "$after" || blocked 'the proposed icon commit does not descend from its review base'
delta=0
observe_git "$root" diff --quiet "$before" "$after" -- "$icon" || delta=$?
[ "$delta" = 1 ] || blocked 'cannot establish a changed icon in this review range'
blob "$root" "$after" "$icon" "$w/icon" || blocked 'the changed icon is not a regular committed file'
blob "$registry_root" "$evidence" "$registry" "$w/registry" || blocked 'the shared registry is not a regular committed file'
od -An -tx1 -N4 "$w/icon" > "$w/type" || blocked 'cannot read the changed icon header'
[ "$(tr -d '[:space:]' < "$w/type")" = 69636e73 ] || blocked 'the changed icon lacks an ICNS header'
shasum -a 256 < "$w/icon" > "$w/hash" && read -r digest rest < "$w/hash" || exit 2
status=0
awk -v hash="$digest" '
 /^[[:space:]]*#/ || NF==0 {next}
 {
  if(length($1)!=64 || $1~/[^a-fA-F0-9]/ || (NF>1 && $2!~/^#/))bad=1
  if(seen[tolower($1)]++)bad=1
 }
 END {if(bad)exit 2;exit !(hash in seen)}
' "$w/registry" || status=$?
case "$status" in
 0)verdict=pass;reason='the shared registry contains the exact changed placeholder bytes';remedy=-;;
 1)verdict=fail;reason='the shared registry lacks the declared placeholder checksum';remedy='include the exact SHA-256 in the registry revision reviewed with this change';;
 *)blocked 'the shared registry is malformed or contains duplicate checksums';;
esac
subject=$(printf '%s' "$icon" | sh "$SELF/format.sh" encode) || exit 2
{
 printf 'schema\tshipyard-policy/v1\n'
 printf 'identity\ticon-base\t%s\nidentity\ticon-commit\t%s\nidentity\tregistry-commit\t%s\nidentity\ticon-sha256\t%s\n' "$before" "$after" "$evidence" "$digest"
 printf 'result\tplaceholder-registered\t%s\t%s\t%s\t%s\nend\t5\n' "$verdict" "$subject" "$reason" "$remedy"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
