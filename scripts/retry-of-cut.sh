#!/bin/sh
# platform: host-agnostic -- CI-only (release-decision.sh, under a hold): gh reads the run it retries
#   usage: retry-of-cut.sh RUN_ID [--repo OWNER/NAME]
#          env in: GITHUB_SHA and GITHUB_WORKFLOW_REF (this run's), MAVERICKS_GH (gh, by default)
#          Is RUN_ID a person's cut that this run, a runner-loss retry, may finish? Prints OK=RUN_ID and exits 0
#          when RUN_ID was a workflow_dispatch by a person (not a *[bot] actor), on this run's head sha and this
#          run's workflow, and its "release decision" annotation said publish=yes (every one, and at least one).
#          Anything else prints REFUSE=<why> and exits 1, an unreadable run, job list or annotation included:
#          a check that cannot see keeps the hold. Exit 2 on a usage error.
# spec: tests/retry-of-cut-test.sh -- QUEUE 360: recaulk's cut 51309696093 lost modern-smoke, and its retry
#       51319386031, dispatched by github-actions[bot], decided SKIP=held; a retry_of names the cut it finishes
set -eu
usage() { echo "usage: retry-of-cut.sh RUN_ID [--repo OWNER/NAME]" >&2; exit 2; }
[ "$#" -ge 1 ] || usage
ID="$1"; shift
REPO=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --repo) [ "$#" -ge 2 ] || usage; REPO="$2"; shift 2 ;;
    *) usage ;;
  esac
done
refuse() { echo "REFUSE=$1"; exit 1; }
case "$ID" in ''|*[!0-9]*) refuse "retry_of '$ID' is not a run id" ;; esac
[ -n "${GITHUB_SHA:-}" ] || refuse "this run has no GITHUB_SHA to compare"
[ -n "${GITHUB_WORKFLOW_REF:-}" ] || refuse "this run has no GITHUB_WORKFLOW_REF to compare"
# platform: GITHUB_WORKFLOW_REF is OWNER/NAME/<path>@<ref>, and a run's .path is <path>
wf="${GITHUB_WORKFLOW_REF%@*}"; wf="${wf#*/}"; wf="${wf#*/}"
if [ -n "$REPO" ]; then base="repos/$REPO"; else base="repos/{owner}/{repo}"; fi
gh="${MAVERICKS_GH:-gh}"
TAB="$(printf '\t')"

rec="$("$gh" api "$base/actions/runs/$ID" --jq '[.event, (.triggering_actor.login // ""), .head_sha, .path] | @tsv' 2>/dev/null)" \
  || refuse "cannot read run $ID"
event="${rec%%"$TAB"*}"; rest="${rec#*"$TAB"}"
actor="${rest%%"$TAB"*}"; rest="${rest#*"$TAB"}"
sha="${rest%%"$TAB"*}"; path="${rest#*"$TAB"}"
[ "$event" = workflow_dispatch ] || refuse "run $ID was a ${event:-run of no event}, not a workflow_dispatch"
[ -n "$actor" ] || refuse "run $ID names no triggering actor"
case "$actor" in *'[bot]') refuse "run $ID was dispatched by $actor, not a person" ;; esac
[ "$sha" = "$GITHUB_SHA" ] || refuse "run $ID ran $sha, not this run's $GITHUB_SHA"
[ "$path" = "$wf" ] || refuse "run $ID ran $path, not this run's $wf"

jobs="$("$gh" api "$base/actions/runs/$ID/jobs" --paginate --jq '.jobs[].id' 2>/dev/null)" || refuse "cannot read run $ID's jobs"
seen=no
for j in $jobs; do
  ann="$("$gh" api "$base/check-runs/$j/annotations" --paginate --jq '.[] | [.title, .message] | @tsv' 2>/dev/null)" \
    || refuse "cannot read job $j's annotations"
  while IFS= read -r a; do
    [ "${a%%"$TAB"*}" = "release decision" ] || continue
    seen=yes
    case " ${a#*"$TAB"} " in *' publish=yes '*) : ;; *) refuse "run $ID decided publish=no" ;; esac
  done <<EOF
$ann
EOF
done
[ "$seen" = yes ] || refuse "run $ID left no release decision annotation"
echo "OK=$ID"
