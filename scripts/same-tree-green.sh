#!/bin/sh
# platform: host-agnostic
#   usage: same-tree-green.sh stamp
#          same-tree-green.sh find OWNER/REPO "JOB-LINES"     (find needs gh, authenticated via GH_TOKEN)
#          same-tree-green.sh find-for-run EVENT FULL_BUILD PUBLISH OWNER/REPO "JOB-LINES"
#          stamp prints same-tree.<tree>.<blob>.<ver>: <tree> is HEAD's git tree, <blob> the git
#          blob of the running workflow file (named by GITHUB_WORKFLOW_REF), <ver> is
#          $SHIPYARD_VERSION. It prints nothing, and exits 0, when any part is unknown or when
#          GITHUB_SHA is set and HEAD is not that commit.
#          find prints the ID of the newest earlier run whose artifact carries that stamp, or
#          nothing. A run qualifies only when it is in this repo, ran the same workflow file path, was a
#          push or pull_request that concluded success, is not $GITHUB_RUN_ID, and its artifact has
#          not expired; at least one non-blank JOB line must be given (JOB-LINES is newline-separated,
#          one job name per line) and every one must have concluded success in it, matched exactly
#          against the jobs API name. Any doubt, an API error included, prints nothing and exits 0:
#          only a usage error exits non-zero. Truncated artifact/job pages and ambiguous required
#          job names leave the build enabled.
# spec: tests/same-tree-green-test.sh
set -eu

usage() { echo "usage: same-tree-green.sh stamp | find OWNER/REPO \"JOB-LINES\" | find-for-run EVENT FULL_BUILD PUBLISH OWNER/REPO \"JOB-LINES\"" >&2; exit 2; }

stamp() {
  [ -n "${SHIPYARD_VERSION:-}" ] || return 0
  wf="${GITHUB_WORKFLOW_REF:-}"
  wf="${wf%%@*}"
  case "$wf" in (*/*/.github/*) ;; (*) return 0 ;; esac
  wf="${wf#*/*/}"
  if [ -n "${GITHUB_SHA:-}" ]; then
    head="$(git rev-parse HEAD 2>/dev/null)" || return 0
    [ "$head" = "$GITHUB_SHA" ] || return 0
  fi
  tree="$(git rev-parse 'HEAD^{tree}' 2>/dev/null)" || return 0
  blob="$(git rev-parse "HEAD:$wf" 2>/dev/null)" || return 0
  echo "same-tree.$tree.$blob.$SHIPYARD_VERSION"
}

api() {
  errf="$(mktemp "${TMPDIR:-/tmp}/same-tree-green.XXXXXX")"
  if ! out="$(gh api "$@" 2>"$errf")"; then
    echo "::warning::same-tree-green: gh api $1 failed: $out $(cat "$errf")" >&2
    rm -f "$errf"
    return 1
  fi
  rm -f "$errf"
  printf '%s\n' "$out"
}

find_run() {
  repo="$1"; jobs_wanted="$2"
  s="$(stamp)"
  [ -n "$s" ] || return 0
  wfpath="${GITHUB_WORKFLOW_REF:-}"
  wfpath="${wfpath%%@*}"
  wfpath="${wfpath#*/*/}"
  ids="$(api "repos/$repo/actions/artifacts?name=$s&per_page=100" \
    -q 'if ((.artifacts | type) != "array" or .total_count != (.artifacts | length) or .total_count > 100)
        then error("incomplete artifact page")
        else [.artifacts[] | select(.expired == false)] | sort_by(.created_at) | reverse | .[] | .workflow_run.id end')" || return 0
  [ -n "$ids" ] || return 0
  repo_id="$(api "repos/$repo" -q .id)" || return 0
  for id in $ids; do
    [ "$id" != "${GITHUB_RUN_ID:-}" ] || continue
    facts="$(api "repos/$repo/actions/runs/$id" \
      -q '"\(.head_repository.id) \(.event) \(.conclusion) \(.path)"')" || return 0
    case "$facts" in
      ("$repo_id push success $wfpath"|"$repo_id pull_request success $wfpath") ;;
      (*) continue ;;
    esac
    names="$(api "repos/$repo/actions/runs/$id/jobs?per_page=100" \
      -q 'if ((.jobs | type) != "array" or .total_count != (.jobs | length) or .total_count > 100)
          then error("incomplete job page")
          else .jobs | group_by(.name) | .[] | select(length == 1) | .[0] | select(.conclusion == "success") | .name end')" || return 0
    ok=1; any=0
    while IFS= read -r j; do
      [ -n "$j" ] || continue
      any=1
      printf '%s\n' "$names" | grep -Fxq -- "$j" || { ok=0; break; }
    done <<EOF
$jobs_wanted
EOF
    if [ "$ok" = 1 ] && [ "$any" = 1 ]; then echo "$id"; return 0; fi
  done
  return 0
}

eligibility() {
  self=$(CDPATH='' cd "$(dirname "$0")" && pwd -P) || return 2
  sh "$self/policy/workflow/same-tree-force.sh" "$@"
}

case "${1:-}" in
  (stamp) [ $# -eq 1 ] || usage; stamp ;;
  (find) [ $# -eq 3 ] || usage; find_run "$2" "$3" ;;
  (eligibility) [ $# -eq 4 ] || usage; shift; eligibility "$@" ;;
  (find-for-run)
    [ $# -eq 6 ] || usage
    decision=$(eligibility "$2" "$3" "$4") || exit 2
    case "$decision" in reuse-eligible)find_run "$5" "$6";;build-required);;*)exit 2;;esac ;;
  (*) usage ;;
esac
