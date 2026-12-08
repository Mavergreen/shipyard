#!/bin/sh
# platform: host-agnostic
#   usage: release-decision.sh --product SHORT [--repo OWNER/NAME]
#          env in: GITHUB_EVENT_NAME, GITHUB_REF, LOCAL_RELEASE (the workflow's local_release input),
#                  GITHUB_TRIGGERING_ACTOR else GITHUB_ACTOR (who asked: a hold yields only to a person)
#          The one publish decision a release.yml version-check makes, on a push and on a dispatch alike, so
#          one change has one publisher. Prints four lines, for $GITHUB_OUTPUT:
#            version=<tag>  publish=yes|no  mode=auto|local  reason=<why>
#          Only main publishes (reason=not-main otherwise). On main:
#            local-release   a person's dispatch asked for local_release: N+1, ungated (choosing it is the
#                            decision); a *[bot] actor's (reconcile, a retry) is gated like a push below
#            new-version     port only: the auto version is not a tag yet (a new upstream, N=1)
#            PUBLISH...      release-needed.sh --own-code answers PUBLISH: the declared state has no release,
#                            or own code changed since the release carrying it; publishes the next version
#                            (port: N+1, mode local; every other scheme: the auto version, which is
#                            already the next one -- never a tag before it publishes)
#            SKIP=...        release-needed.sh's SKIP, unchanged
#            SKIP=held       release-hold.sh: a declared hold stops every path above but one:
#            local-release-over-hold  a local_release dispatch by a person (not a *[bot] actor) publishes N+1
#          Exit 2 on a usage error; a failing helper exits non-zero and decides nothing.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a declared state, not an event"
# spec: tests/release-decision-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage() { echo "usage: release-decision.sh --product SHORT [--repo OWNER/NAME]" >&2; exit 2; }
P=""; REPO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --product) [ $# -ge 2 ] || usage; P="$2"; shift 2 ;;
    --repo) [ $# -ge 2 ] || usage; REPO="$2"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$P" ] || usage

mode="$(sh "$SELF/release-mode.sh")"
scheme="$(sh "$SELF/versioning.sh" --product "$P" | cut -f1)"
full="$(sh "$SELF/release-version.sh" --product "$P" --mode "$mode")"
rel=no
case "${GITHUB_EVENT_NAME:-}:${GITHUB_REF:-}" in
  push:refs/heads/main|workflow_dispatch:refs/heads/main)
    # spec: scripts/release-hold.sh -- QUEUE 245: reconcile and retry dispatch local_release as github-actions[bot]
    actor="${GITHUB_TRIGGERING_ACTOR:-${GITHUB_ACTOR:-}}"
    if sh "$SELF/release-hold.sh" > /dev/null; then
      if [ "$mode" = local ] && [ "$GITHUB_EVENT_NAME" = workflow_dispatch ] && [ -n "$actor" ]; then
        case "$actor" in *'[bot]') reason=SKIP=held ;; *) rel=yes; reason=local-release-over-hold ;; esac
      else
        reason=SKIP=held
      fi
    elif [ "$mode" = local ] && case "$actor" in *'[bot]') false ;; *) true ;; esac; then
      rel=yes; reason=local-release
    elif [ "$mode" = auto ] && [ "$scheme" = port ] && ! git rev-parse -q --verify "refs/tags/$full" > /dev/null; then
      rel=yes; reason=new-version
    else
      digest="$(sh "$SELF/release-state.sh")"
      reason="$(sh "$SELF/release-needed.sh" --digest "$digest" --version "$full" ${REPO:+--repo "$REPO"} --own-code)"
      case "$reason" in
        PUBLISH*)
          rel=yes
          if [ "$scheme" = port ]; then
            mode=local; full="$(sh "$SELF/release-version.sh" --product "$P" --mode local)"
          fi ;;
      esac
    fi ;;
  *) reason=not-main ;;
esac
printf 'version=%s\npublish=%s\nmode=%s\nreason=%s\n' "$full" "$rel" "$mode" "$reason"
