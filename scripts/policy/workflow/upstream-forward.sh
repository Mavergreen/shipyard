#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-upstream-dispatch-test.sh -- predict the known Tailscale forward-only recipe from immutable upstream bytes and observed port tags.
set -eu
LC_ALL=C;export LC_ALL
POLICY=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" = 4 ] || exit 2
root=$1;snapshot=$2;checkout=$3;target_digest=$4
fail() { printf '%s\n' "$1" >&2;exit 2; }
# spec: tests/fixtures/policy/workflows/index.tsv -- the historical release.yml at 2e55b12d7153b6e5f4c252849409d7296a8f6977 includes tag comparison and publishing guard.
[ "$target_digest" = afd984a4658818a04cf1eabd4dc51c739b235df8b3fd41545be45900466d470e ] ||
 fail 'the target does not match the reviewed forward-only release recipe'
checkout=$(CDPATH='' cd "$checkout" && pwd -P) || fail 'the pinned upstream checkout is unavailable'
evidence_root=$root
. "$POLICY/test-evidence-library.sh"
evidence_prepare_path "$checkout" || fail 'trusted Git reader is unavailable'
. "$POLICY/../lib/vercmp.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-forward.XXXXXX");evidence_work=$w
trap 'rm -rf "$w"' EXIT
read_git() {
 env -i PATH="$PATH" LC_ALL=C TMPDIR="$w" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
  GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null sh "$POLICY/git-read.sh" "$@"
}
origin() {
 observed_origin=$(read_git "$1" github-repository) || return 2
 printf '%s\n' "$observed_origin" | tr '[:upper:]' '[:lower:]'
}
[ "$(origin "$root")" = mavergreen/tailscale ] ||
 fail 'the port origin is not the reviewed Tailscale repository'
[ "$(origin "$checkout")" = tailscale/tailscale ] ||
 fail 'the pinned upstream checkout has an unexpected origin'
sh "$POLICY/freeze-input.sh" "$root" "$snapshot" build/derive-upstream-version.sh "$w/derive" ||
 fail 'the tracked upstream derivation source is unavailable'
# spec: tests/fixtures/policy/upstream-dispatch/tailscale-derive-upstream.source -- the reviewed hook reads VERSION.txt at the tracked GitHub REF.
derive_hash=$(evidence_hash "$w/derive") || exit 2
[ "$derive_hash" = 3ea126a1d11e0714e2bff0fc2b300d05c54714e6bc44bcbd365c43ad966fa281 ] ||
 fail 'the tracked upstream derivation source differs from the reviewed reader'
sh "$POLICY/freeze-input.sh" "$root" "$snapshot" components/tailscale/version "$w/pin" ||
 fail 'the tracked pinned upstream metadata is unavailable'
awk -F '=' '
 $1=="REPO" && $2=="https://github.com/tailscale/tailscale.git" && NF==2 {repo++;next}
 $1=="REF" && $2~/^v(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$/ && NF==2 {refs++;ref=$2;next}
 $1=="DIGEST" && $2~/^[0-9a-f]+$/ && length($2)==40 && NF==2 {digests++;digest=$2;next}
 /^[[:space:]]*($|#)/ {next}
 {bad=1}
 END{if(bad || repo!=1 || refs!=1 || digests!=1)exit 2;print ref,digest}
' "$w/pin" > "$w/pin-fields" || fail 'the pinned upstream REF and DIGEST are incomplete or unsupported'
read -r ref digest < "$w/pin-fields" || exit 2
tag_commit() { read_git "$checkout" rev-parse --verify "refs/tags/$ref^{commit}"; }
[ "$(tag_commit)" = "$digest" ] || fail 'the pinned upstream REF does not resolve to its tracked DIGEST'
read_git "$checkout" ls-tree "$digest" -- VERSION.txt > "$w/tree" || fail 'the pinned upstream VERSION.txt tree entry is unavailable'
awk -F '\t' '$1~/^100(644|755) blob [0-9a-f]+$/ && $2=="VERSION.txt" {n++} END{exit !(NR==1 && n==1)}' "$w/tree" ||
 fail 'the pinned upstream VERSION.txt is not a regular file'
read_git "$checkout" show "$digest:VERSION.txt" > "$w/version" || fail 'the pinned upstream VERSION.txt bytes are unavailable'
tr -d '[:space:]' < "$w/version" > "$w/trimmed" || exit 2
version=$(cat "$w/trimmed") || exit 2
[ "$ref" = "v$version" ] || fail 'the pinned upstream VERSION.txt and REF disagree'
[ "$(tag_commit)" = "$digest" ] || fail 'the pinned upstream tag moved during observation'
[ "$(read_git "$root" rev-parse --is-shallow-repository)" = false ] ||
 fail 'the port checkout is shallow and has incomplete local tag evidence'
read_git "$root" version-refs > "$w/refs" || fail 'the port release tags are unavailable'
awk -F '\t' '
 $1~/^refs\/replace\// {bad=1;next}
 $1~/^refs\/tags\/.*-mavericks[.]/ {
  tag=$1;sub(/^refs\/tags\//,"",tag)
  if(tag!~/^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)-mavericks[.][1-9][0-9]*$/)bad=1
  sub(/-mavericks[.][0-9]+$/,"",tag);print tag
 }
 END{exit bad?2:0}
' "$w/refs" > "$w/upstreams" || fail 'the port tags include an unsupported release spelling or replacement ref'
[ -s "$w/upstreams" ] || fail 'the observed checkout has no local published-port tag baseline'
newest=
while IFS= read -r known;do
 if [ -z "$newest" ];then
  newest=$known
  continue
 fi
 ranking=$(ver_cmp "$known" "$newest") || exit 2
 [ "$ranking" != 1 ] || newest=$known
done < "$w/upstreams"
order=$(ver_cmp "$version" "$newest") || exit 2
case "$order" in 1)publish=yes;;0|-1)publish=no;;*)exit 2;;esac
read_git "$root" version-refs > "$w/after" && cmp -s "$w/refs" "$w/after" ||
 fail 'local port tags changed during the forward-only comparison'
version_hash=$(evidence_hash "$w/version") && tags_hash=$(evidence_hash "$w/refs") || exit 2
printf 'identity\tforward-publication\t%s\n' "$publish"
printf 'identity\tforward-tag-scope\tobserved-local-refs\n'
printf 'identity\tforward-pinned-upstream\t%s\n' "$version"
printf 'identity\tforward-upstream-commit\t%s\n' "$digest"
printf 'identity\tforward-upstream-version-sha256\t%s\n' "$version_hash"
printf 'identity\tforward-newest-local-upstream\t%s\n' "$newest"
printf 'identity\tforward-local-refs-sha256\t%s\n' "$tags_hash"
