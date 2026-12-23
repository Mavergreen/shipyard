#!/bin/sh
# platform: host-agnostic -- CI only (gh, authenticated through GH_TOKEN with actions: read and contents: read)
#   usage: smoke-reuse.sh check OWNER/REPO KEY
#          Prints the ID of a pull request run whose modern-smoke passed on the pkgs whose
#          smoke-key.sh key is KEY, so this run may skip its own; prints nothing otherwise. A run
#          qualifies only when its modern-smoke-passed-KEY artifact has not expired, it is in this repo
#          (not a fork), it was a pull_request run of this workflow file (named by GITHUB_WORKFLOW_REF),
#          it is not $GITHUB_RUN_ID, and its head commit's tree is the tree of $GITHUB_SHA: a
#          pull_request run executes the PR's own workflow, so only a head whose tree is the merged
#          one ran the smoke the merged workflow says it did. Any doubt, an API error included, prints
#          nothing and exits 0, so the smoke runs: only a usage error exits non-zero.
# spec: tests/smoke-reuse-test.sh
set -eu

usage() { echo "usage: smoke-reuse.sh check OWNER/REPO KEY" >&2; exit 2; }

api() {
  errf="$(mktemp "${TMPDIR:-/tmp}/smoke-reuse.XXXXXX")"
  if ! out="$(gh api "$@" 2>"$errf")"; then
    echo "::warning::smoke-reuse: gh api $1 failed: $out $(cat "$errf")" >&2
    rm -f "$errf"
    return 1
  fi
  rm -f "$errf"
  printf '%s\n' "$out"
}

check() {
  repo="$1"; key="$2"
  case "$key" in (*[!0-9a-f]*|'') return 0 ;; esac
  [ "${#key}" -eq 64 ] || return 0
  [ -n "${GITHUB_SHA:-}" ] || return 0
  wfpath="${GITHUB_WORKFLOW_REF:-}"
  wfpath="${wfpath%%@*}"
  case "$wfpath" in (*/*/.github/*) ;; (*) return 0 ;; esac
  wfpath="${wfpath#*/*/}"
  hits="$(api "repos/$repo/actions/artifacts?name=modern-smoke-passed-$key&per_page=100" \
    -q '[.artifacts[] | select(.expired|not)] | sort_by(.created_at) | reverse | .[] | "\(.workflow_run.id) \(.workflow_run.head_sha)"')" || return 0
  [ -n "$hits" ] || return 0
  repo_id="$(api "repos/$repo" -q .id)" || return 0
  tree="$(api "repos/$repo/git/commits/$GITHUB_SHA" -q .tree.sha)" || return 0
  [ -n "$tree" ] || return 0
  printf '%s\n' "$hits" | while read -r id head; do
    [ "$id" != "${GITHUB_RUN_ID:-}" ] || continue
    facts="$(api "repos/$repo/actions/runs/$id" -q '"\(.head_repository.id) \(.event) \(.path) \(.head_sha)"')" || exit 0
    [ "$facts" = "$repo_id pull_request $wfpath $head" ] || continue
    t="$(api "repos/$repo/git/commits/$head" -q .tree.sha)" || exit 0
    [ "$t" = "$tree" ] || continue
    echo "$id"
    exit 0
  done
  return 0
}

case "${1:-}" in
  (check) [ $# -eq 3 ] || usage; check "$2" "$3" ;;
  (*) usage ;;
esac
