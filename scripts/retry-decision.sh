#!/bin/sh
# platform: host-agnostic
#   usage: retry-decision.sh VERSION REPO_URL GITHUB_REF RECONCILE
#          stdout: RETRY  or  SKIP=<not-main|reconcile-run|tag-free>
#          exit 1 when the answer is unknown (git ls-remote fails) or on an unexpected argument.
set -eu
[ "$#" -eq 4 ] || { echo "usage: retry-decision.sh VERSION REPO_URL GITHUB_REF RECONCILE" >&2; exit 1; }
VER="$1"; URL="$2"; REF="$3"; RECONCILE="$4"
[ -n "$VER" ] && [ -n "$URL" ] || { echo "retry-decision: VERSION and REPO_URL are required" >&2; exit 1; }
case "$RECONCILE" in
  true|false|"") ;;
  *) echo "retry-decision: RECONCILE must be true, false or empty, not '$RECONCILE'" >&2; exit 1 ;;
esac

[ "$REF" = refs/heads/main ] || { echo "SKIP=not-main"; exit 0; }
[ "$RECONCILE" != true ] || { echo "SKIP=reconcile-run"; exit 0; }

tag=refs/tags/$VER
git check-ref-format "$tag" || { echo "retry-decision: invalid tag name $VER" >&2;exit 1; }
rc=0
refs=$(GIT_TERMINAL_PROMPT=0 git ls-remote --exit-code --refs --tags -- "$URL" "$tag" 2>/dev/null) || rc=$?
case "$rc" in
 2) if [ -z "$refs" ];then echo 'SKIP=tag-free';exit 0;fi ;;
 0) if printf '%s\n' "$refs" | awk -F '\t' -v tag="$tag" '
     NF==2 && $2==tag && $1~/^[0-9a-f]+$/ && (length($1)==40 || length($1)==64) {valid++}
     END{exit NR!=1 || valid!=1}
    ';then echo RETRY;exit 0;fi ;;
esac
echo "retry-decision: could not read one exact tag from $URL (git ls-remote exit $rc)" >&2
exit 1
