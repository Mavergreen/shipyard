#!/bin/sh
# platform: host-agnostic
#   usage: retry-decision.sh [--head SHA] VERSION REPO_URL GITHUB_REF RECONCILE
#          stdout: RETRY  or  SKIP=<not-main|reconcile-run|tag-free|own-release>
#          own-release: with --head, the tag names SHA, this run's own commit, so the release already exists.
#          exit 1 when the answer is unknown (git ls-remote fails) or on an unexpected argument.
# spec: tests/retry-decision.bats "own-release" -- nodejs-24 49169168490 re-dispatched for a tag on its own commit
set -eu
HEAD_SHA=""
if [ "${1:-}" = --head ]; then [ "$#" -ge 2 ] || { echo "usage: retry-decision.sh [--head SHA] VERSION REPO_URL GITHUB_REF RECONCILE" >&2; exit 1; }; HEAD_SHA="$2"; shift 2; fi
[ "$#" -eq 4 ] || { echo "usage: retry-decision.sh [--head SHA] VERSION REPO_URL GITHUB_REF RECONCILE" >&2; exit 1; }
VER="$1"; URL="$2"; REF="$3"; RECONCILE="$4"
[ -n "$VER" ] && [ -n "$URL" ] || { echo "retry-decision: VERSION and REPO_URL are required" >&2; exit 1; }
case "$RECONCILE" in
  true|false|"") ;;
  *) echo "retry-decision: RECONCILE must be true, false or empty, not '$RECONCILE'" >&2; exit 1 ;;
esac

[ "$REF" = refs/heads/main ] || { echo "SKIP=not-main"; exit 0; }
[ "$RECONCILE" != true ] || { echo "SKIP=reconcile-run"; exit 0; }

set +e
refs="$(git ls-remote --tags "$URL" "refs/tags/$VER" 2>/dev/null)"
rc=$?
set -e
if [ "$rc" -ne 0 ]; then
  echo "retry-decision: could not read tags from $URL (git ls-remote exit $rc)" >&2
  exit 1
fi
[ -n "$refs" ] || { echo "SKIP=tag-free"; exit 0; }
if [ -n "$HEAD_SHA" ]; then
  peeled="$(printf '%s\n' "$refs" | awk -v t="refs/tags/$VER^{}" '$2 == t { print $1 }')"
  [ -n "$peeled" ] || peeled="$(printf '%s\n' "$refs" | awk 'NR == 1 { print $1 }')"
  [ "$peeled" != "$HEAD_SHA" ] || { echo "SKIP=own-release"; exit 0; }
fi
echo "RETRY"
