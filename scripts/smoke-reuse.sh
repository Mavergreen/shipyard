#!/bin/sh
# platform: host-agnostic -- CI only (gh, authenticated through GH_TOKEN with actions: read and contents: read)
#   usage: smoke-reuse.sh check OWNER/REPO KEY
#          Prints the ID of a pull request run whose modern-smoke passed on the files whose smoke-key.sh
#          key is KEY, so this run may skip its own; prints nothing otherwise. A run qualifies only when:
#          - its modern-smoke-passed-KEY artifact has not expired;
#          - it is a pull_request run of this workflow file (named by GITHUB_WORKFLOW_REF) in this repo
#            (not a fork), and not $GITHUB_RUN_ID, whose head is the artifact's;
#          - its head commit has the tree of $GITHUB_SHA;
#          - it carries one modern-smoke-merge-SHA artifact, naming the commit the run checked out:
#            a pull_request run executes refs/pull/N/merge, the head merged with the base of that
#            moment, not the head, and the API names only the head. That commit must have the head as
#            a parent and the tree of $GITHUB_SHA, so the workflow that ran, and wrote both records, is
#            the merged one, byte for byte; and the head's own tree must match too, so no workflow in
#            the head that the merge drops could have written them;
#          - on its latest attempt, every job named in SMOKE_JOBS (newline-separated; default
#            modern-smoke; a matrix leg "NAME (...)" counts as NAME) exists and concluded success, with no
#            step that failed, was cancelled or timed out (a continue-on-error step that failed counts),
#            but for the record's own step ("smoke-reuse record", or the action's default name).
#          Records repeat when more than one leg wrote them (upload-artifact@v7 keeps a second artifact of
#          one name, measured 2026-12-23), so a hit's run is judged once and its merge records count by
#          name.
#          Every list is read one page of 100: a run with more artifacts or jobs than that fails safe.
#          Any doubt, an API error included, prints nothing and exits 0, so the smoke runs: only a usage
#          error exits non-zero.
# spec: tests/smoke-reuse-test.sh
set -eu

usage() { echo "usage: smoke-reuse.sh check OWNER/REPO KEY" >&2; exit 2; }
note() { echo "smoke-reuse: run $1: $2" >&2; }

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

hex40() { case "$1" in (*[!0123456789abcdef]*|'') return 1 ;; esac; [ "${#1}" -eq 40 ]; }

check() {
  repo="$1"; key="$2"
  case "$key" in (*[!0123456789abcdef]*|'') return 0 ;; esac
  [ "${#key}" -eq 64 ] || return 0
  [ -n "${GITHUB_SHA:-}" ] || return 0
  wfpath="${GITHUB_WORKFLOW_REF:-}"
  wfpath="${wfpath%%@*}"
  case "$wfpath" in (*/*/.github/*) ;; (*) return 0 ;; esac
  wfpath="${wfpath#*/*/}"
  smoke="${SMOKE_JOBS:-modern-smoke}"
  printf '%s\n' "$smoke" | grep -q '[^[:space:]]' || return 0
  hits="$(api "repos/$repo/actions/artifacts?name=modern-smoke-passed-$key&per_page=100" \
    -q '[.artifacts[] | select(.expired|not)] | sort_by(.created_at) | reverse | .[] | "\(.workflow_run.id) \(.workflow_run.head_sha)"')" || return 0
  [ -n "$hits" ] || return 0
  hits="$(printf '%s\n' "$hits" | awk '!seen[$1]++')"
  repo_id="$(api "repos/$repo" -q .id)" || return 0
  tree="$(api "repos/$repo/git/commits/$GITHUB_SHA" -q .tree.sha)" || return 0
  [ -n "$tree" ] || return 0
  while read -r id head; do
    [ "$id" != "${GITHUB_RUN_ID:-}" ] || continue
    facts="$(api "repos/$repo/actions/runs/$id" -q '"\(.head_repository.id) \(.event) \(.path) \(.head_sha)"')" || return 0
    [ "$facts" = "$repo_id pull_request $wfpath $head" ] || { note "$id" "not this repo's pull_request run of $wfpath at its artifact's head"; continue; }
    t="$(api "repos/$repo/git/commits/$head" -q .tree.sha)" || return 0
    [ "$t" = "$tree" ] || { note "$id" "its head $head has another tree"; continue; }
    merges="$(api "repos/$repo/actions/runs/$id/artifacts?per_page=100" \
      -q '[.artifacts[] | select(.name | startswith("modern-smoke-merge-")) | .name] | unique | .[]')" || return 0
    [ "$(printf '%s\n' "$merges" | grep -c .)" -eq 1 ] || { note "$id" "has no one modern-smoke-merge record"; continue; }
    merge="${merges#modern-smoke-merge-}"
    hex40 "$merge" || { note "$id" "its merge record names no commit"; continue; }
    m="$(api "repos/$repo/git/commits/$merge" -q '"\(.tree.sha) \([.parents[].sha] | join(","))"')" || return 0
    case ",${m#* }," in (*",$head,"*) ;; (*) note "$id" "its merge commit $merge has not its head as a parent"; continue ;; esac
    [ "${m%% *}" = "$tree" ] || { note "$id" "its merge commit $merge has another tree"; continue; }
    jobs="$(api "repos/$repo/actions/runs/$id/jobs?filter=latest&per_page=100" \
      -q '"total\t\(.total_count)", (.jobs[] | "\(.conclusion)\t\([.steps[]? | select((.name // "") as $n | $n != "smoke-reuse record" and ($n | startswith("Run Mavergreen/shipyard/.github/actions/smoke-reuse@") | not)) | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out")] | length)\t\(.name)")')" || return 0
    total="$(printf '%s\n' "$jobs" | awk -F '\t' '$1 == "total" { print $2; exit }')"
    case "$total" in (''|*[!0-9]*) note "$id" "its jobs list has no count"; continue ;; esac
    [ "$total" -le 100 ] || { note "$id" "has $total jobs, more than the one page read"; continue; }
    jobs="$(printf '%s\n' "$jobs" | awk -F '\t' '$1 != "total"')"
    ok=1
    while IFS= read -r want; do
      [ -n "$want" ] || continue
      legs="$(printf '%s\n' "$jobs" | awk -F '\t' -v w="$want" '$3 == w || index($3, w " (") == 1')"
      [ -n "$legs" ] || { note "$id" "has no $want job on its latest attempt"; ok=0; break; }
      bad="$(printf '%s\n' "$legs" | awk -F '\t' '$1 != "success" || $2 != "0"')"
      [ -z "$bad" ] || { note "$id" "its $want did not pass on its latest attempt: $(printf '%s' "$bad" | cut -f3 | tr '\n' ' ')"; ok=0; break; }
    done <<EOF
$smoke
EOF
    [ "$ok" = 1 ] || continue
    echo "$id"
    return 0
  done <<EOF
$hits
EOF
  return 0
}

case "${1:-}" in
  (check) [ $# -eq 3 ] || usage; check "$2" "$3" ;;
  (*) usage ;;
esac
