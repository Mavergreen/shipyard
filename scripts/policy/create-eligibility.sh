#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-create-eligibility-test.sh -- match a supplied exact approval tuple against the local readonly create-review.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -ge 14 ] && [ "$2:$4:$6:$8" = --source-root:--source-revision:--maintainer:--maintainer-id ] || exit 2
policy_sha=$1;root=$3;revision=$5;maintainer=$7;maintainer_id=$9
shift 9
provider_observation=
if [ "$1" = --provider-observation ];then
 [ "$#" -ge 7 ] && [ -n "$2" ] || exit 2
 provider_observation=$2
 shift 2
fi
[ "$#" -ge 5 ] && [ "$1" = -- ] || exit 2
shift
case "${#revision}" in 40|64);;*)exit 2;;esac
case "$revision" in *[!0-9a-f]*)exit 2;;esac
case "$maintainer_id" in ''|0*|*[!0-9]*)exit 2;;esac
case "$maintainer" in ''|-*|*-|*[!A-Za-z0-9-]*)exit 2;;esac
repository=$(printf 'Mavergreen/%s\n' "$1" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/create-eligibility.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/approval"
shasum -a 256 < "$w/approval" > "$w/hash"
read -r approval_sha rest < "$w/hash"
proposal=-;source_evidence=unavailable;approval_evidence=unverified;approval_provenance=supplied
if [ -n "$provider_observation" ] && [ ! -s "$w/approval" ];then approval_provenance=none;fi
namespace=invalid;provider_sha=-;actor=-;actor_id=-;repo_id=-;org_id=-;observed_at=-
report() {
 {
  printf 'schema\tshipyard-policy/v1\n'
  printf 'identity\tscope\trepository-creation-approval-eligibility\n'
  printf 'identity\texecution-authority\tnone\n'
  printf 'identity\trepository\t%s\n' "$repository"
  printf 'identity\tsource-revision\t%s\n' "$revision"
  printf 'identity\tproposal-sha256\t%s\n' "$proposal"
  printf 'identity\tapproval-input-sha256\t%s\n' "$approval_sha"
  printf 'identity\tapproval-provenance\t%s\n' "$approval_provenance"
  printf 'identity\tmaintainer-login\t%s\n' "$maintainer"
  printf 'identity\tmaintainer-id\t%s\n' "$maintainer_id"
  printf 'identity\tpolicy-sha256\t%s\n' "$policy_sha"
  rows=11
  if [ -n "$provider_observation" ];then
   printf 'identity\tsource-evidence\t%s\nidentity\tapproval-evidence\t%s\n' "$source_evidence" "$approval_evidence"
   printf 'identity\tnamespace-evidence\t%s\nidentity\tprovider-observation-sha256\t%s\n' "$namespace" "$provider_sha"
   printf 'identity\tprovider-actor\t%s\nidentity\tprovider-actor-id\t%s\n' "$actor" "$actor_id"
   printf 'identity\tprovider-repository-id\t%s\nidentity\tprovider-organization-id\t%s\n' "$repo_id" "$org_id"
   printf 'identity\tprovider-observed-at\t%s\n' "$observed_at"
   rows=20
  fi
  printf 'result\trepo-create-approved\t%s\t%s\t%s\t%s\n' "$1" "$repository" "$2" "$3"
  printf 'end\t%s\n' "$rows"
 } > "$w/report"
 sh "$SELF/format.sh" validate "$w/report"
 cat "$w/report"
 [ "$1" = pass ] || exit 2
}
read_provider() {
 [ -f "$provider_observation" ] && [ ! -L "$provider_observation" ] &&
  cat < "$provider_observation" > "$w/provider.json" &&
  hash=$(shasum -a 256 < "$w/provider.json") || return 2
 provider_sha=${hash%% *}
 sh "$SELF/structured/read.sh" read-json "$w/provider.json" --out "$w/model" &&
  awk -f "$SELF/structured/validate.awk" "$w/model" &&
  sh "$SELF/structured/bind-source.sh" "$w/model" "$w/provider.json" json &&
  awk -v repository="$repository" -f "$SELF/create-prerequisite.awk" "$w/model" > "$w/provider-result" &&
  cmp -s "$provider_observation" "$w/provider.json" || return 2
 tab=$(printf '\t')
 IFS="$tab" read -r namespace actor actor_id repo_id org_id observed_at < "$w/provider-result"
}
if [ -n "$provider_observation" ] && ! read_provider;then
 namespace=invalid;actor=-;actor_id=-;repo_id=-;org_id=-;observed_at=-
fi
root=$(sh "$SELF/repository-root.sh" "$root") ||
 report blocked 'the named Shipyard source checkout is unavailable' 'select the exact checkout being reviewed'
actual=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) ||
 report blocked 'the selected source revision is unavailable' 'select the exact checkout being reviewed'
[ "$actual" = "$revision" ] ||
 report blocked 'the source checkout revision differs from the review' 'review the exact current source revision'
# spec: tests/policy-create-eligibility-test.sh -- read candidate blobs as data and render only through the trusted installed entrypoint.
for entry in scripts/setup-family-repo.sh scripts/repo-topics.sh scripts/policy/format.sh scripts/policy/rules/topics-create-plan.sh;do
 if ! sh "$SELF/git-read.sh" "$root" show "$revision:$entry" > "$w/committed" ||
    ! cmp -s "$w/committed" "$SELF/../${entry#scripts/}";then
  report blocked 'the trusted setup sources differ from the reviewed revision' 'use matching setup and topic policy source'
 fi
done
if ! sh "$SELF/../setup-family-repo.sh" create-review "$@" > "$w/proposal" ||
   ! sh "$SELF/format.sh" validate "$w/proposal";then
 report blocked 'the exact creation proposal could not be rendered' 'review the valid repository name description and topics'
fi
proposal=$(awk -F '\t' -v repository="$repository" '
 $1=="identity" && $2=="repository" && $3==repository {repo++}
 $1=="identity" && $2=="proposal-sha256" && length($3)==64 && $3~/^[a-f0-9]+$/ {digest=$3;n++}
 END{if(repo!=1 || n!=1)exit 2;print digest}
' "$w/proposal") || report blocked 'the rendered proposal identity is unavailable' 'render a fresh exact creation proposal'
actual=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) ||
 report blocked 'the source revision became unreadable during review' 'read the same exact source again'
[ "$actual" = "$revision" ] ||
 report blocked 'the source revision changed during review' 'review the current source again'
source_evidence=matched
if [ -n "$provider_observation" ] && [ ! -s "$w/approval" ];then
 approval_evidence=pending
 report blocked 'the proposal matches the source and maintainer authorization is pending' 'obtain an explicit decision bound to this exact review'
fi
tr -d '\000' < "$w/approval" > "$w/plain"
if ! cmp -s "$w/approval" "$w/plain" || ! awk -F '\t' -v repository="$repository" -v revision="$revision" \
    -v proposal="$proposal" -v maintainer="$maintainer" -v maintainer_id="$maintainer_id" '
 BEGIN {
  expected["repository"]=repository;expected["source-revision"]=revision;expected["proposal-sha256"]=proposal
  expected["maintainer-login"]=maintainer;expected["maintainer-id"]=maintainer_id
  expected["decision"]="approve-repository-creation"
 }
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-create-approval/v1")bad=1;next}
 ended {bad=1;next}
 $1=="end" {if(NF!=2 || $2!="6" || count!=6)bad=1;ended=1;next}
 $1=="identity" {
  if(NF!=3 || !($2 in expected) || seen[$2]++ || ("exact:" $3)!=("exact:" expected[$2]))bad=1
  count++;next
 }
 {bad=1}
 END{exit !(ended && !bad)}
' "$w/approval";then
 approval_evidence=supplied-mismatch
 report blocked 'the supplied approval does not match the repository source proposal and maintainer' 'obtain an explicit decision bound to this exact review'
fi
approval_evidence=supplied-matching
if [ -n "$provider_observation" ];then
 report blocked 'the supplied decision matches and the namespace observation leaves creation blocked' 'confirm authorization and provider availability separately'
fi
report pass 'the supplied named decision matches this exact repository creation review' 'confirm authenticated maintainer approval separately'
