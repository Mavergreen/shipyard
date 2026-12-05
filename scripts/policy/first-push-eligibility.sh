#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-first-push-eligibility-test.sh -- compare a supplied named maintainer decision with a fresh readonly first-push proposal.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 12 ] && [ "$1:$3:$5:$7:$9:${11}" = --root:--revision:--ref:--maintainer:--maintainer-id:--decision ] || exit 2
root=$(sh "$SELF/repository-root.sh" "$2") || exit 2
revision=$4;ref=$6;maintainer=$8;maintainer_id=${10};decision=${12}
case "${#revision}" in 40|64);;*)exit 2;;esac
case "$revision" in *[!a-f0-9]*)exit 2;;esac
case "$maintainer" in ''|-*|*-|*[!A-Za-z0-9-]*)exit 2;;esac
case "$maintainer_id" in ''|0*|*[!0-9]*)exit 2;;esac
[ -f "$decision" ] && [ ! -L "$decision" ] || exit 2
decision_parent=$(CDPATH='' cd "$(dirname "$decision")" && pwd -P) || exit 2
case "$decision_parent/" in "$root/"*)printf 'first-push-eligibility: supply the decision outside the proposed checkout\n' >&2;exit 2;;esac
decision=$decision_parent/$(basename "$decision")
w=$(mktemp -d "${TMPDIR:-/tmp}/first-push-eligibility.XXXXXX")
trap 'rm -rf "$w"' EXIT
cp "$decision" "$w/decision" || exit 2
digest() { sum=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${sum%% *}"; }
decision_hash=$(digest "$w/decision") || exit 2
repository=-;proposal=-;snapshot=-
encoded_ref=$(printf '%s' "$ref" | sh "$SELF/format.sh" encode) || exit 2
report() {
 {
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tfirst-push-approval-eligibility\n'
  printf 'identity\texecution-authority\tnone\nidentity\tapproval-provenance\tsupplied\n'
  printf 'identity\trepository\t%s\nidentity\tref\t%s\nidentity\trevision\t%s\n' "$repository" "$encoded_ref" "$revision"
  printf 'identity\tproposal-sha256\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tdecision-input-sha256\t%s\n' "$proposal" "$snapshot" "$decision_hash"
  printf 'identity\tmaintainer-login\t%s\nidentity\tmaintainer-id\t%s\n' "$maintainer" "$maintainer_id"
  printf 'result\thistory-first-push-approved\t%s\t%s\t%s\t%s\n' "$1" "$repository" "$2" "$3"
  printf 'end\t12\n'
 } > "$w/report"
 sh "$SELF/format.sh" validate "$w/report" || exit 2
 cat "$w/report" || exit 2
 [ "$1" = pass ] || exit 2
}
if ! sh "$SELF/first-push-review.sh" --root "$root" --revision "$revision" --ref "$ref" --out "$w/proposal" ||
   ! sh "$SELF/format.sh" validate "$w/proposal";then
 report blocked 'the exact prospective history could not be rendered' 'review an unchanged complete linear local history'
fi
repository=$(awk -F '\t' '$1=="identity" && $2=="repository" {value=$3;n++}END{if(n!=1)exit 2;print value}' "$w/proposal") || exit 2
snapshot=$(awk -F '\t' '$1=="identity" && $2=="snapshot-sha256" && length($3)==64 && $3~/^[a-f0-9]+$/ {value=$3;n++}END{if(n!=1)exit 2;print value}' "$w/proposal") || exit 2
proposal=$(digest "$w/proposal") || exit 2
tr -d '\000' < "$w/decision" > "$w/plain" || exit 2
if ! cmp -s "$w/decision" "$w/plain" || ! awk -F '\t' -v repository="$repository" -v ref="$encoded_ref" \
   -v revision="$revision" -v proposal="$proposal" -v maintainer="$maintainer" -v maintainer_id="$maintainer_id" '
 BEGIN {
  expected["repository"]=repository;expected["ref"]=ref;expected["revision"]=revision
  expected["proposal-sha256"]=proposal;expected["maintainer-login"]=maintainer
  expected["maintainer-id"]=maintainer_id;expected["decision"]="approve-first-push"
 }
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-first-push-approval/v1")bad=1;next}
 ended {bad=1;next}
 $1=="end" {if(NF!=2 || $2!="7" || count!=7)bad=1;ended=1;next}
 $1=="identity" {
  if(NF!=3 || !($2 in expected) || seen[$2]++ || ("exact:" $3)!=("exact:" expected[$2]))bad=1
  count++;next
 }
 {bad=1}
 END{exit !(ended && !bad)}
' "$w/decision";then
 report blocked 'the supplied decision differs from the exact history destination or named maintainer' 'obtain a decision bound to the current review'
fi
if [ -L "$decision" ] || ! cmp -s "$decision" "$w/decision";then
 report blocked 'the supplied decision changed during verification' 'supply a stable copy of the exact decision'
fi
report pass 'the supplied named decision matches the exact prospective history' \
 'verify attributable approval per-commit execution and provider history separately'
