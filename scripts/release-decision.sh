#!/bin/sh
# platform: host-agnostic
#   usage: release-decision.sh --product SHORT [--repo OWNER/NAME] [--as-main]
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
#            SKIP=deliberate-publish  a declared deliberate-publish: only a person's local_release dispatch
#                            publishes, so an auto run (a push, or --as-main for a merge) publishes nothing
#            SKIP=held       release-hold.sh: a declared hold stops every path above but one:
#            local-release-over-hold  a local_release dispatch by a person (not a *[bot] actor) publishes N+1
#            retry-of-cut/<run>  a *[bot] runner-loss retry whose RETRY_OF names that person's cut, vouched for by
#                            retry-of-cut.sh (a person's dispatch, this sha and workflow, publish=yes); else held
#          --as-main  what a push of this checkout to main would decide, for a pull request's merge commit: the
#                     same four answers, printed as as_main_version= as_main_publish= as_main_mode= as_main_reason=
#                     so no release job reading publish= can take it. It refuses (exit 2) anything that could
#                     publish: an event other than pull_request (unset is a developer's shell), a LOCAL_RELEASE,
#                     or GITHUB_REF=refs/heads/main.
#          Exit 2 on a usage error; a failing helper exits non-zero and decides nothing.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a declared state, not an event"
# spec: tests/release-decision-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage() { echo "usage: release-decision.sh --product SHORT [--repo OWNER/NAME] [--as-main]" >&2; exit 2; }
P=""; REPO=""; AS_MAIN=no
while [ $# -gt 0 ]; do
  case "$1" in
    --product) [ $# -ge 2 ] || usage; P="$2"; shift 2 ;;
    --repo) [ $# -ge 2 ] || usage; REPO="$2"; shift 2 ;;
    --as-main) AS_MAIN=yes; shift ;;
    *) usage ;;
  esac
done
[ -n "$P" ] || usage
event="${GITHUB_EVENT_NAME:-}:${GITHUB_REF:-}"
if [ "$AS_MAIN" = yes ]; then
  # spec: tests/release-decision-test.sh "as-main refuses" -- a pull request's answer must never be one a release job acts on
  refuse_as_main() { echo "release-decision: --as-main $1, and --as-main runs only where nothing publishes" >&2; exit 2; }
  case "${GITHUB_EVENT_NAME:-}" in ''|pull_request) ;; *) refuse_as_main "with GITHUB_EVENT_NAME=$GITHUB_EVENT_NAME" ;; esac
  [ -z "${LOCAL_RELEASE:-}" ] || refuse_as_main "with LOCAL_RELEASE=$LOCAL_RELEASE"
  [ "${GITHUB_REF:-}" != refs/heads/main ] || refuse_as_main "with GITHUB_REF=refs/heads/main"
  event=push:refs/heads/main
  unset GITHUB_REF  # release-needed.sh reads it; a pull request's refs/pull/N/merge is main's commit once merged
fi

mode="$(sh "$SELF/release-mode.sh")"
scheme="$(sh "$SELF/versioning.sh" --product "$P" | cut -f1)"
full="$(sh "$SELF/release-version.sh" --product "$P" --mode "$mode")"
rel=no
case "$event" in
  push:refs/heads/main|workflow_dispatch:refs/heads/main)
    # spec: scripts/release-hold.sh -- QUEUE 245: reconcile and retry dispatch local_release as github-actions[bot]
    actor="${GITHUB_TRIGGERING_ACTOR:-${GITHUB_ACTOR:-}}"
    if sh "$SELF/release-hold.sh" > /dev/null; then
      if [ "$mode" = local ] && [ "${GITHUB_EVENT_NAME:-}" = workflow_dispatch ] && [ -n "$actor" ]; then
        case "$actor" in
          # spec: scripts/retry-of-cut.sh -- QUEUE 360: a bot's runner-loss retry finishes a person's cut only when
          #       retry-of-cut.sh vouches for the run RETRY_OF names; any refusal, said on stderr, keeps the hold
          *'[bot]')
            reason=SKIP=held
            if [ -n "${RETRY_OF:-}" ]; then
              if vouch="$(sh "$SELF/retry-of-cut.sh" "$RETRY_OF" ${REPO:+--repo "$REPO"})"; then
                rel=yes; reason="retry-of-cut/$RETRY_OF"
              else
                echo "release-decision: retry_of $RETRY_OF keeps the hold: ${vouch#REFUSE=}" >&2
              fi
            fi ;;
          *) rel=yes; reason=local-release-over-hold ;;
        esac
      else
        reason=SKIP=held
      fi
    elif [ "$mode" = local ] && case "$actor" in *'[bot]') false ;; *) true ;; esac; then
      rel=yes; reason=local-release
    # spec: tests/release-decision-test.sh "deliberate-publish" -- a declared deliberate-publish ships only from a person's
    #       local_release dispatch, so a push, and so --as-main for a merge, publishes nothing, whatever moved
    elif [ "$mode" = auto ] && sh "$SELF/deviations.sh" . | awk '$1 == "deliberate-publish" { f = 1 } END { exit !f }'; then
      reason=SKIP=deliberate-publish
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
[ "$AS_MAIN" = no ] || pre=as_main_
printf '%sversion=%s\n%spublish=%s\n%smode=%s\n%sreason=%s\n' "${pre:-}" "$full" "${pre:-}" "$rel" "${pre:-}" "$mode" "${pre:-}" "$reason"
