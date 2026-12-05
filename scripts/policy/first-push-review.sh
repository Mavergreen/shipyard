#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-first-push-review-test.sh -- prepare a read-only, revision-bound initial history review.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;revision=;ref=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--revision)revision=$2;;--ref)ref=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -n "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P)
out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
fail() { printf 'first-push-review: %s\n' "$1" >&2;exit 2; }
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
w=$(mktemp -d "${TMPDIR:-/tmp}/first-push-review.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
git_read proposed-branch-ref "$ref" || fail 'expected a valid refs/heads destination'
repository=$(git_read github-repository) || fail 'expected one literal GitHub origin'
check_clean_head() {
 [ "$(git_read rev-parse --verify HEAD)" = "$revision" ] || fail 'proposed commit differs from HEAD'
 git_read status --porcelain --untracked-files=normal > "$w/status" || fail 'checkout status is unavailable'
 [ ! -s "$w/status" ] || fail 'commit all proposed source before review'
}
check_clean_head
sh "$SELF/snapshot.sh" --root "$root" --out "$w/snapshot" || fail 'source snapshot is unavailable'
sh "$SELF/committed-source.sh" --root "$root" --snapshot "$w/snapshot" --revision "$revision" ||
 fail 'the checkout does not match the proposed commit'
git_read original-review-log "$revision" > "$w/history" || fail 'complete original commit history is unavailable'
awk -F '\t' -v head="$revision" '
 {
  hash=$1;parent=$2;subject=$0
  sub(/^[^\t]*\t[^\t]*\t/,"",subject)
  if(NF<3 || length(hash)!=length(head) || hash!~/^[0-9a-f]+$/ ||
     (NR==1 ? parent!="" : parent!=previous) || seen[hash]++ ||
     subject~/^(fixup|squash|amend)! /)bad=1
  gsub(/%/,"%25",subject);gsub(/\t/,"%09",subject);gsub(/\r/,"%0D",subject)
  printf "result\tfirst-push-history-commit\tpass\t%s\tparent %s, %s\t-\n",hash,(parent==""?"root":parent),subject
  previous=hash
 }
 END {exit (bad || NR==0 || previous!=head)}
' "$w/history" > "$w/commits" || fail 'the proposed history is incomplete, nonlinear or contains unfolded fixups'
check_clean_head
[ "$(git_read github-repository)" = "$repository" ] || fail 'destination changed during review'
sh "$SELF/snapshot.sh" --root "$root" --out "$w/current" &&
 cmp -s "$w/snapshot" "$w/current" || fail 'source changed during review'
shasum -a 256 < "$w/snapshot" > "$w/hash" || exit 2
read -r snapshot remainder < "$w/hash" || exit 2
encoded_ref=$(printf '%s' "$ref" | sh "$SELF/format.sh" encode)
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tfirst-push-history-review\nidentity\texecution-authority\tnone\n'
 printf 'identity\trepository\t%s\nidentity\tref\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\n' "$repository" "$encoded_ref" "$revision" "$snapshot"
 cat "$w/commits"
 printf 'result\thistory-first-push-approved\tblocked\tinitial-push\t%s\t%s\n' \
  'per-commit execution, provider history and explicit maintainer approval are unverified' \
  'show the exact history and record applicable evidence before requesting approval'
 printf 'end\t%s\n' "$(awk 'END{print NR+7}' "$w/commits")"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX")
cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
