#!/bin/sh
# platform: host-agnostic
#   usage: check-release-assets-declaration.sh CALLER_CHECKOUT
# spec: tests/policy-publisher-assets-test.sh -- notes-only publication needs a reason recorded in the caller's checked-out commit.
set -eu
LC_ALL=C;export LC_ALL
[ "$#" = 1 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/release-assets-declaration.XXXXXX");trap 'rm -rf "$w"' EXIT
refuse() { printf '%s\n' 'check-release-assets-declaration: add one committed release-assets: none deviation with a reason' >&2;exit 1; }
GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
caller=$(sh "$SELF/policy/repository-root.sh" "$1") || refuse
git_read() { sh "$SELF/policy/git-read.sh" "$caller" "$@"; }
head=$(git_read rev-parse --verify 'HEAD^{commit}') || refuse
git_read ls-tree "$head" -- INGREDIENTS.md > "$w/tree" || refuse
awk -F '\t' 'NF==2 && $1~/^100(644|755) blob / && $2=="INGREDIENTS.md" {n++} END{exit !(NR==1 && n==1)}' "$w/tree" || refuse
git_read show "$head:INGREDIENTS.md" > "$w/INGREDIENTS.md" || refuse
[ "$(git_read rev-parse --verify 'HEAD^{commit}')" = "$head" ] || refuse
sh "$SELF/deviations.sh" "$w" > "$w/deviations" || refuse
# spec: scripts/deviations.sh -- the normalized bare and wildcard scopes share
#       a marker. Require the corresponding bare source line in this section.
awk '
 /^## Conformance deviations[ \t]*$/ {inside=1;next}
 /^## / {inside=0}
 inside && /^- *release-assets[ \t]*:[ \t]+none[.,:;]?[ \t]+[^ \t]/ {n++}
 END{exit n!=1}
' "$w/INGREDIENTS.md" || refuse
awk '$1=="release-assets" {n++;if($2!="*" || $3!~/^none[.,:;]?$/ || NF<4)bad=1} END{exit bad || n!=1}' "$w/deviations" || refuse
