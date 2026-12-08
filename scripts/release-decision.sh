#!/bin/sh
# platform: host-agnostic
#   usage: release-decision.sh --product SHORT [--repo OWNER/NAME]
#          env in: GITHUB_EVENT_NAME, GITHUB_REF, LOCAL_RELEASE (the workflow's local_release input)
#          The one publish decision a release.yml version-check makes, on a push and on a dispatch alike, so
#          one change has one publisher. Prints four lines, for $GITHUB_OUTPUT:
#            version=<tag>  publish=yes|no  mode=auto|local  reason=<why>
#          Only main publishes (reason=not-main otherwise). On main:
#            local-release   a dispatch asked for local_release: N+1
#            new-version     the auto version is not a tag yet (a new upstream, N=1)
#            PUBLISH...      release-needed.sh --own-code answers PUBLISH: the declared state has no release,
#                            or own code changed since the release carrying it; publishes N+1 (mode local)
#            SKIP=...        release-needed.sh's SKIP, unchanged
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
full="$(sh "$SELF/release-version.sh" --product "$P" --mode "$mode")"
rel=no
case "${GITHUB_EVENT_NAME:-}:${GITHUB_REF:-}" in
  push:refs/heads/main|workflow_dispatch:refs/heads/main)
    if [ "$mode" = local ]; then
      rel=yes; reason=local-release
    elif ! git rev-parse -q --verify "refs/tags/$full" > /dev/null; then
      rel=yes; reason=new-version
    else
      digest="$(sh "$SELF/release-state.sh")"
      reason="$(sh "$SELF/release-needed.sh" --digest "$digest" --version "$full" ${REPO:+--repo "$REPO"} --own-code)"
      case "$reason" in
        PUBLISH*)
          rel=yes; mode=local
          full="$(sh "$SELF/release-version.sh" --product "$P" --mode local)" ;;
      esac
    fi ;;
  *) reason=not-main ;;
esac
printf 'version=%s\npublish=%s\nmode=%s\nreason=%s\n' "$full" "$rel" "$mode" "$reason"
