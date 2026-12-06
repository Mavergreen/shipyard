#!/bin/sh
# platform: host-agnostic
# spec: tests/lifecycle-preflight-test.sh -- proposal-bound source and observation readiness grants no operation or approval authority.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P);P=$SELF/policy
operation=;root=;observed=;proposal=;out=;upstream_checkout=;pin_review=;booking=;pr_review=;push_purpose=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in
  --operation)operation=$2;;--root)root=$2;;--observed)observed=$2;;--proposal)proposal=$2;;
  --out)out=$2;;--upstream-checkout)upstream_checkout=$2;;--shipyard-pin-review)pin_review=$2;;--macos-booking)[ -n "$2" ] || exit 2;booking=$2;;--pr-review)[ -n "$2" ] || exit 2;pr_review=$2;;--push-purpose)[ -n "$2" ] || exit 2;push_purpose=$2;;*)exit 2;;
 esac
 shift 2
done
case "$operation" in setup|push|release|review);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$observed" ] && [ ! -L "$observed" ] && [ -f "$proposal" ] && [ ! -L "$proposal" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)echo 'lifecycle-preflight: output must be outside the source checkout' >&2;exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/lifecycle-preflight.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
fail() { printf 'lifecycle-preflight: %s\n' "$1" >&2;exit 2; }
code=$(sh "$P/helper-digest.sh") || exit 2
for input in proposal observed;do
 case "$input" in proposal)original=$proposal;;observed)original=$observed;;esac
 cp "$original" "$w/$input" || exit 2
 tr -d '\000' < "$w/$input" > "$w/nonul";cmp -s "$w/$input" "$w/nonul" || fail 'NUL in planning input'
done
SHIPYARD_LIFECYCLE_NOW=$(date +%s);export SHIPYARD_LIFECYCLE_NOW
awk -f "$P/lifecycle-frame.awk" "$w/proposal" "$w/observed" > "$w/data" || exit 2
value() { awk -F '\t' -v key="$1" '$1=="proposal" && $2==key {print $3}' "$w/data"; }
[ "$(value operation)" = "$operation" ] || fail 'operation differs from the bound proposal'
revision=$(value revision);base=$(value base-revision);ref=$(value ref);repository=$(value repository)
# spec: tests/lifecycle-preflight-test.sh -- preserve origin-free offline planning and bind any configured GitHub origin.
read_origin() {
 origin_status=0
 origin=$(sh "$P/git-read.sh" "$root" github-repository) || origin_status=$?
 case "$origin_status" in
  0)printf '%s\n' "$origin" | tr '[:upper:]' '[:lower:]';;
  1)return 0;;
  *)return 2;;
 esac
}
bound_origin=$(read_origin) || fail 'repository origin binding requires one literal supported GitHub origin when configured'
planned_origin=$(printf '%s\n' "$repository" | tr '[:upper:]' '[:lower:]')
[ -z "$bound_origin" ] || [ "$bound_origin" = "$planned_origin" ] || fail 'GitHub origin does not match the planned repository'
head=$(sh "$P/git-read.sh" "$root" rev-parse --verify HEAD) || fail 'current commit is unavailable'
[ "$head" = "$revision" ] || fail 'source commit differs from the proposal'
sh "$P/git-read.sh" "$root" status --porcelain --untracked-files=normal > "$w/status" || fail 'source status is unavailable'
[ ! -s "$w/status" ] || fail 'commit the complete proposed source before lifecycle review'
sh "$P/snapshot.sh" --root "$root" --out "$w/source" || exit 2
sha() { shasum -a 256 < "$1" > "$w/hash" || return 2;read -r digest rest < "$w/hash" || return 2;printf '%s\n' "$digest"; }
snapshot=$(sha "$w/source")
[ "$snapshot" = "$(value snapshot-sha256)" ] || fail 'source snapshot differs from the proposal'
sh "$P/committed-source.sh" --root "$root" --snapshot "$w/source" --revision "$revision" || fail 'tracked source does not match the immutable proposed commit'
: > "$w/results";status=0
field() { printf '%s' "$1" | sh "$P/format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$(field "$3")" "$(field "$4")" "$(field "$5")" >> "$w/results"
 case "$2" in blocked)status=2;;fail)[ "$status" = 2 ] || status=1;;esac
}
result lifecycle-proposal-bound pass "$revision" 'source and operation match the proposal and the supplied repository and ref evidence' '-'
# spec: scripts/policy/explain/transition-plan-current.md -- a declared transition carries its checked exit into the bound operation preflight.
if awk -F '\t' '
 $1=="subject" && $2~/^(compatibility-decisions|transition-decisions|transition-exits)[.]tsv$/ {found=1}
 END{exit !found}
' "$w/source";then
 sh "$P/rules/transitions.sh" transition-plan-current --root "$root" --snapshot "$w/source" > "$w/transitions" ||
  fail 'the transition plan could not be checked'
 sh "$P/format.sh" validate "$w/transitions" || fail 'the checked transition plan is malformed'
 transition_status=0
 awk -F '\t' '
  $1=="result" && $2=="transition-plan-current" {
   print;n++
   if($3=="blocked")blocked=1
   if($3=="fail")failed=1
  }
  END{exit (!n || blocked) ? 2 : failed ? 1 : 0}
 ' "$w/transitions" >> "$w/results" || transition_status=$?
 [ "$transition_status" = 0 ] || status=$transition_status
fi
case "$operation" in
 setup)result lifecycle-operation-context blocked "$operation" 'this operation still requires its scoped history/review evidence adapter' 'complete the operation-specific review workflow before execution';;
 review)
  if [ -z "$pr_review" ];then
   result lifecycle-operation-context blocked "$operation" 'this operation still requires its scoped history/review evidence adapter' 'complete the operation-specific review workflow before execution'
  fi;;
 push|release)
  history_query=ancestor
  [ "$ref" != refs/heads/main ] || history_query=linear-ancestor
  ancestry=0;sh "$P/git-read.sh" "$root" "$history_query" "$base" "$revision" > "$w/ancestry-out" 2> "$w/ancestry-error" || ancestry=$?
  case "$ancestry" in
   0)result history-fast-forward pass "$revision" 'original offline commit history contains the observed base' '-';;
   1)result history-fast-forward fail "$revision" 'observed base is not an ancestor of the proposed commit' 'rebase the proposal onto the current remote base';;
   3)result history-fast-forward fail "$revision" 'the proposed main update adds a merge commit' 'rebase the proposal into a linear update';;
   *)result history-fast-forward blocked "$revision" 'original commit ancestry cannot be measured' 'restore complete original offline commit objects';;
  esac;;
esac
# spec: tests/policy-consumer-pin-review-test.sh -- optional temporary patch review keeps provider observations separate from push authority.
if [ -n "$pin_review" ];then
 pin_status=2
 if [ "$operation" = push ] && [ "$ancestry" = 0 ];then
  pin_status=0
  sh "$P/workflow/consumer-pin-review.sh" "$root" "$w/source" "$base" "$revision" "$pin_review" \
   "$SHIPYARD_LIFECYCLE_NOW" > "$w/pin-review" || pin_status=$?
 fi
 case "$pin_status" in
  0)
   pin_tab=$(printf '\t')
   IFS="$pin_tab" read -r pin_path pin_detail pin_exit < "$w/pin-review" || fail 'Shipyard pin review is unbound'
   result shipyard-pin-explicit pass "$pin_path" "$pin_detail" "$pin_exit";;
  1)result shipyard-pin-explicit fail "$ref" 'the workflow replacement, release identity, rationale or return to @v1 differs from the cited evidence' 'review the proposed diff and the exact prior Shipyard patch release';;
  *)result shipyard-pin-explicit blocked "$ref" 'the temporary Shipyard patch review lacks complete source-bound release evidence' 'supply the current intent, exact published release and direct tag observation';;
 esac
fi
# spec: tests/policy-macos-booking-test.sh -- a complete request lists coordinator evidence and leaves the operation blocked.
if [ -n "$booking" ];then
 booking_status=2
 if [ "$operation" = push ] && [ "$ancestry" = 0 ];then
  booking_status=0
  sh "$P/workflow/macos-booking.sh" "$root" "$w/source" "$base" "$revision" "$ref" "$repository" \
   "$booking" > "$w/booking" || booking_status=$?
 fi
 case "$booking_status" in
  0)
   if [ -s "$w/booking" ];then
    booking_tab=$(printf '\t')
    while IFS="$booking_tab" read -r job runner minutes;do
     result macos-runner-booking-job pass "$job" "$runner, expected $minutes minutes" '-'
    done < "$w/booking"
    result macos-runner-booking blocked "$ref" 'complete macOS runner request for the bound repository and revision awaits coordinator approval' 'request go-now or go-after from the coordinator before initiating the operation'
   else
    result macos-runner-booking not-applicable "$ref" 'applicable tracked workflow graphs have no potential hosted macOS job' '-'
   fi;;
  3)result macos-runner-booking blocked "$ref" 'expected minutes do not match the exact hosted macOS job and runner inventory' 'supply one estimate per identified job and runner label';;
  *)result macos-runner-booking blocked "$ref" 'hosted runner scope lacks a complete source-bound workflow graph' 'resolve the trigger context, reusable workflow and runner source before requesting capacity';;
 esac
fi
# spec: tests/policy-pr-approval-request-test.sh -- a scoped review request can identify the protected check and ask for agreement but never create a PR.
if [ -n "$pr_review" ];then
 pr_sample=$(awk -F '\t' '$1=="observation" && $2=="sampled-at" {print $3}' "$w/data")
 if [ "$operation" = review ] && sh "$P/workflow/pr-approval-request.sh" "$root" "$w/source" "$base" "$revision" \
    "$repository" "$(value repository-id)" "$ref" "$pr_sample" "$pr_review" > "$w/pr-review";then
  pr_tab=$(printf '\t')
  IFS="$pr_tab" read -r pr_head pr_source pr_context pr_checks pr_reason < "$w/pr-review" || fail 'PR review request is unbound'
  result pr-explicit-check pass "$pr_source" "observed GitHub Actions requirement $pr_context, checks SHA-256 $pr_checks" '-'
  result pr-explicit blocked "$pr_head" "$pr_reason" 'ask the maintainer for explicit agreement for this PR before creating it'
 else
  result pr-explicit blocked "$ref" 'the PR request lacks a bound rationale and unique configured PR-only source check' 'review the target commit, source applicability and same-repository protection observations'
 fi
fi
# spec: tests/policy-push-purpose-test.sh -- review the stated CI purpose for the exact push and any probe cleanup.
if [ -n "$push_purpose" ];then
 if [ "$operation" = push ] && [ "$ancestry" = 0 ] &&
    sh "$P/workflow/push-purpose.sh" "$root" "$w/source" "$base" "$revision" "$ref" "$repository" "$push_purpose" > "$w/push-purpose";then
  purpose_tab=$(printf '\t')
  IFS="$purpose_tab" read -r purpose_path purpose_detail purpose_next < "$w/push-purpose" || fail 'push purpose is unbound'
  result push-purpose pass "$purpose_path" "$purpose_detail" "$purpose_next"
 else
  result push-purpose blocked "$ref" 'the exact push lacks a bound CI purpose, applicable workflow or valid probe cleanup' 'review the intended workflow, commit range and any cleanup for the proposed branch'
 fi
fi
# spec: scripts/policy/explain/publish-predicted.md -- bind known direct and upstream-dispatched decisions to the actual main proposal.
release_workflow=.github/workflows/release.yml
if [ "$operation:$ref" = push:refs/heads/main ] && {
   [ "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" = mavergreen/shipyard ] ||
   awk -F '\t' -v path="$release_workflow" '$1=="subject" && $2==path {found=1} END{exit !found}' "$w/source"
 };then
 prediction_status=2
 if [ "$ancestry" = 0 ];then
  prediction_status=0
  sh "$P/workflow/main-publish-prediction.sh" "$root" "$w/source" "$revision" "$repository" \
   "$base" "$upstream_checkout" > "$w/prediction" || prediction_status=$?
 fi
 case "$prediction_status" in
  0)
   read -r engine decision tag newest < "$w/prediction" || fail 'the publication prediction is unbound'
   case "$engine:$decision" in
    counter:yes|counter:no)result publish-predicted pass "$release_workflow" "the bound main push counter shipping decision is $decision at the observed local tags" '-';;
    port:yes|port:no)result publish-predicted pass "$release_workflow" "the bound main push port decision is $decision for $tag at the observed local tags" '-';;
    upstream:yes|upstream:no)result publish-predicted pass .github/workflows/release-on-bump.yml \
      "the bound upstream-dispatched publication decision is $decision for upstream $tag against $newest at the observed local tags" '-';;
    upstream-pending:)result publish-predicted blocked .github/workflows/release-on-bump.yml \
      'the proposal selects the upstream dispatch, but the immutable upstream version input is unavailable' \
      'supply the pinned upstream checkout to verify the forward-only decision';;
    upstream-excluded:)result publish-predicted not-applicable .github/workflows/release-on-bump.yml \
      'the upstream dispatch excludes the proposed main change paths' '-';;
    inapplicable:)result publish-predicted pass "$release_workflow" 'the direct release workflow excludes this main push' '-';;
    *)fail 'the publication prediction contains an unknown decision';;
   esac;;
  3)result publish-predicted blocked "$release_workflow" 'the tracked release workflow has no verified prediction recipe' 'review its actual version, dispatch and publish gates before proposing the main push';;
  *)result publish-predicted blocked "$release_workflow" 'the publication decision lacks a verified source route or immutable version and local tag evidence' 'inspect the tracked version and publish steps and restore the required version inputs and tags';;
 esac
fi
# spec: scripts/check-readme-reviewed.sh -- only complete release history selects the existing first-release marker gate; Git tags do not.
if [ "$operation" = release ];then
 release_coverage=$(awk -F '\t' '$1=="coverage" && $2=="releases" {print $3}' "$w/data")
 if [ "$release_coverage" != complete ];then
  result first-readme-reviewed blocked README.md 'release history is unavailable; first-release applicability is unknown' 'obtain fresh complete authenticated Releases API observations'
 elif awk -F '\t' '$1=="release" {found=1} END{exit !found}' "$w/data";then
  result first-readme-reviewed not-applicable README.md 'the complete observation contains an existing release; this check applies only to the first release' '-'
 elif ! awk -F '\t' '$1=="subject" && $2=="README.md" {found=1} END{exit !found}' "$w/source";then
  result first-readme-reviewed fail README.md 'the first release has no tracked README' 'add and review the README at the proposed commit'
 elif ! sh "$P/freeze-input.sh" "$root" "$w/source" README.md "$w/readme";then
  result first-readme-reviewed blocked README.md 'the proposed README is unavailable, changed, or not regular tracked source' 'restore the source-bound README before review'
 else
  readme_status=0
  sh "$SELF/check-readme-reviewed.sh" "$w/readme" > "$w/readme-output" 2> "$w/readme-error" || readme_status=$?
  case "$readme_status" in
   0)result first-readme-reviewed pass README.md 'the proposed README has no generated unreviewed marker; authorship is not measured' '-';;
   1)result first-readme-reviewed fail README.md 'the proposed README retains the generated unreviewed marker' 'review and edit the README and remove its visible marker';;
   *)result first-readme-reviewed blocked README.md 'the shared first-release README check could not complete' 'restore the complete trusted reader and its inputs';;
  esac
 fi
fi
# spec: tests/policy-notes-readme-test.sh -- review an existing legacy notes README for this release only.
if [ "$operation" = release ];then
 notes_readme=release-notes/README.md;notes_readme_status=0
 sh "$P/rules/release-notes-readme.sh" "$root" "$w/source" || notes_readme_status=$?
 case "$notes_readme_status" in
  0)result notes-readme-next-release pass "$notes_readme" 'the selected release carries the generated one-line guide pointer' '-';;
  1)result notes-readme-next-release fail "$notes_readme" 'the selected release still carries legacy notes instructions' 'generate the guide pointer with release-notes.sh --readme-pointer and commit it for this release';;
  3)result notes-readme-next-release not-applicable "$notes_readme" 'this repository has no legacy notes README to migrate' '-';;
  *)result notes-readme-next-release blocked "$notes_readme" 'the tracked notes README is unavailable as regular source' 'restore the exact tracked notes README for this release review';;
 esac
fi
# spec: tests/lifecycle-preflight-test.sh -- a proposal updating main's workflow files needs an inactive observed queue.
protect_workflows=no
if [ "$operation" = push ] && [ "$ref" = refs/heads/main ]; then
 sh "$P/git-read.sh" "$root" diff --name-only --no-renames "$base" "$revision" -- .github/workflows > "$w/workflow-changes" || fail 'workflow mutation scope is unavailable'
 if [ -s "$w/workflow-changes" ];then protect_workflows=yes;fi
fi
tab=$(printf '\t');items=0;active=0;unclassified_active=0
while IFS="$tab" read -r tag a b c d e f;do
 case "$tag" in
  coverage)
   if [ "$b" = complete ];then result lifecycle-observation-coverage pass "$a" 'input records complete collection coverage; authenticated provider verification remains separate' '-'
   else result lifecycle-observation-coverage blocked "$a" "collection could not complete: $b" 'obtain a fresh complete Fleet observation';fi;;
  issue|pull)
   if [ "$tag:$b:$c" = 'issue:renovate[bot]:Dependency Dashboard' ];then
    result open-work-inspected not-applicable "$d" 'Renovate Dependency Dashboard is excluded' '-'
   else
    title=$(printf '%s' "$c" | sh "$P/format.sh" decode)
    result open-work-inspected blocked "$d" "open $tag by $b: $title" 'present relevance and any proposed reply to the maintainer; do not post automatically'
    items=$((items+1))
   fi;;
  run|run-head)
   if [ "$b" != completed ];then
    url=https://github.com/$repository/actions/runs/$a
    case "$tag:$d" in run:refs/heads/main|run-head:main)active=$((active+1));;esac
    if [ "$tag" = run-head ];then
     branch=$(printf '%s' "$d" | sh "$P/format.sh" decode)
     context="API head_branch=$branch"
    else context="ref=$d";fi
    result lifecycle-active-run pass "$url" "active run metadata: $context; $b ($c); publication context is unverified" '-'
    if [ "$operation" = release ];then
     result release-run-lock blocked "$url" 'a release proposal overlaps an active run whose publishing role is unverified' 'wait for completion and resample the queue'
    fi
    if [ "$protect_workflows" = yes ];then
     unclassified_active=$((unclassified_active+1))
     result workflow-no-inflight-change blocked "$url" 'an active run could still publish from an older workflow revision' 'wait for completion and resample the queue before updating main'
    fi
   fi;;
 esac
done < "$w/data"
coverage() { awk -F '\t' -v key="$1" '$1=="coverage" && $2==key {print $3}' "$w/data"; }
if [ "$items" = 0 ];then
 if [ "$(coverage pulls):$(coverage issues)" = complete:complete ];then
  result open-work-inspected pass "$repository" 'complete input contains no non-dashboard open work requiring review' '-'
 else result open-work-inspected blocked "$repository" 'open work could not be completely enumerated' 'obtain complete issue and pull-request observations before review';fi
fi
if [ "$(coverage runs)" = complete ];then
 result run-queue-inspected pass "$repository" "complete input contains $active active main-associated runs; inspect the enumerated run contexts before approving an operation" '-'
else result run-queue-inspected blocked "$repository" 'run queue could not be completely enumerated' 'obtain a complete current run observation';fi
workflow_review=blocked
if [ "$protect_workflows" = no ];then
 result workflow-no-inflight-change not-applicable "$ref" 'the proposal does not update workflow files on main' '-'
elif [ "$(coverage runs)" != complete ];then
 result workflow-no-inflight-change blocked "$ref" 'active publishing runs cannot be ruled out from incomplete run observations' 'obtain a fresh, complete run collection'
elif [ "$ancestry" != 0 ];then
 result workflow-no-inflight-change blocked "$ref" 'the proposed main update lacks verified linear history' 'resolve the history finding before reviewing the workflow update'
elif [ "$unclassified_active" = 0 ];then
 workflow_review=pass
 result workflow-no-inflight-change pass "$ref" 'the bound complete run observation contains no active runs at sample time' '-'
fi
# spec: scripts/policy/explain/branch-before-ci-only.md -- a changed workflow is a concrete candidate for exact-commit branch CI review.
if [ "$protect_workflows" = yes ];then
 ci_ref=refs/heads/shipyard-ci-$revision
 sh "$P/git-read.sh" "$root" proposed-branch-ref "$ci_ref" || fail 'could not form a valid CI proposal ref'
 while IFS= read -r workflow_path;do
  case "$workflow_path" in
   .github/workflows/*/*)continue;;
   .github/workflows/*.yml|.github/workflows/*.yaml);;
   *)continue;;
  esac
  if [ "$workflow_review" = pass ];then
   result branch-before-ci-only pass "$workflow_path" \
    'workflow change identified at the proposed commit with a complete inactive run sample' \
    "propose $ci_ref for CI feedback and obtain maintainer agreement before pushing"
  else
   result branch-before-ci-only blocked "$workflow_path" \
    'workflow change identified but its source history or inactive run sample is unresolved' \
    "resolve the workflow update findings before proposing $ci_ref for CI feedback"
  fi
 done < "$w/workflow-changes"
fi
sh "$P/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/source" "$w/after" || fail 'source changed during preflight'
[ "$(sh "$P/git-read.sh" "$root" rev-parse --verify HEAD)" = "$revision" ] || fail 'commit changed during preflight'
[ "$(sh "$P/helper-digest.sh")" = "$code" ] || fail 'trusted helper implementation changed during preflight'
SHIPYARD_LIFECYCLE_NOW=$(date +%s);export SHIPYARD_LIFECYCLE_NOW
awk -f "$P/lifecycle-frame.awk" "$w/proposal" "$w/observed" > "$w/rechecked" || exit 2
cmp -s "$w/data" "$w/rechecked" || fail 'planning inputs changed during preflight'
disposition=ready-for-host-review;[ "$status" = 0 ] || disposition=blocked
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tlifecycle-preflight-observations\nidentity\texecution-authority\tnone\nidentity\tdisposition\t%s\nidentity\toperation\t%s\n' "$disposition" "$operation"
 printf 'identity\trepository\t%s\nidentity\trepository-id\t%s\nidentity\tref\t%s\nidentity\tbase-revision\t%s\nidentity\tmutation-scope\t%s\n' "$repository" "$(value repository-id)" "$ref" "$base" "$(value mutation-scope)"
 printf 'identity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\thelper-sha256\t%s\n' "$revision" "$snapshot" "$code"
 printf 'identity\tproposal-sha256\t%s\nidentity\tobservation-sha256\t%s\n' "$(sha "$w/proposal")" "$(sha "$w/observed")"
 cat "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR+14}' "$w/results")"
} > "$w/report"
sh "$P/format.sh" validate "$w/report" || exit 2
after_origin=$(read_origin) || fail 'GitHub origin became unavailable during preflight'
[ "$after_origin" = "$bound_origin" ] || fail 'GitHub origin changed during preflight'
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=;finished=1
exit "$status"
