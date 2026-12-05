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

SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
workflow_path() {
  EXPECTED_REPO=${1-} LC_ALL=C awk 'BEGIN {
    raw=ENVIRON["GITHUB_WORKFLOW_REF"]
    if(raw!~/^[A-Za-z0-9_-][A-Za-z0-9_.-]*\/[A-Za-z0-9_.-]+\/[.]github\/workflows\/[A-Za-z0-9_.-]+[.]ya?ml@[^@[:space:]]+$/)exit 1
    split(raw,parts,"/");repo=parts[1] "/" parts[2]
    if(parts[2]=="." || parts[2]==".." ||
       (ENVIRON["EXPECTED_REPO"]!="" && tolower(ENVIRON["EXPECTED_REPO"])!=tolower(repo)))exit 1
    raw=substr(raw,length(repo)+2);sub(/@.*$/,"",raw)
    print raw
  }'
}

# spec: tests/same-tree-green-test.sh -- the stamp describes the original commit and its regular workflow blob.
stamp() (
  wf="$1"
  if ! printf '%s\n' "${SHIPYARD_VERSION:-}" | LC_ALL=C awk '/^v?[0-9]+[.][0-9]+[.][0-9]+$/ {ok=1} END{exit !(NR==1 && ok)}';then return 0;fi
  GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
  root=$(sh "$SELF/policy/repository-root.sh" . 2>/dev/null) || return 0
  git_read() { sh "$SELF/policy/git-read.sh" "$root" "$@" 2>/dev/null; }
  head=$(git_read rev-parse --verify 'HEAD^{commit}') || return 0
  [ -z "${GITHUB_SHA:-}" ] || [ "$GITHUB_SHA" = "$head" ] || return 0
  tree=$(git_read rev-parse --verify "$head^{tree}") || return 0
  entry=$(git_read ls-tree "$head" -- "$wf") || return 0
  blob=$(printf '%s\n' "$entry" | LC_ALL=C awk -v workflow="$wf" '
    NF==4 && $1~/^100(644|755)$/ && $2=="blob" && $3~/^[0-9a-f]+$/ && (length($3)==40 || length($3)==64) && $4==workflow {blob=$3}
    END{if(NR!=1 || !blob)exit 1;print blob}
  ') || return 0
  [ "$(git_read rev-parse --verify 'HEAD^{commit}')" = "$head" ] || return 0
  printf 'same-tree.%s.%s.%s\n' "$tree" "$blob" "$SHIPYARD_VERSION"
)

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
  wfpath=$(workflow_path "$repo") || return 0
  s="$(stamp "$wfpath")"
  [ -n "$s" ] || return 0
  ids="$(api "repos/$repo/actions/artifacts?name=$s&per_page=100" \
    -q 'if ((.artifacts | type) != "array" or .total_count != (.artifacts | length) or .total_count > 100)
        then error("incomplete artifact page")
        else [.artifacts[] | select(.expired == false)] | sort_by(.created_at) | reverse | .[] | .workflow_run.id end')" || return 0
  [ -n "$ids" ] || return 0
  repo_id="$(api "repos/$repo" -q .id)" || return 0
  case "$repo_id" in ''|0|*[!0-9]*)return 0;;esac
  for id in $ids; do
    case "$id" in ''|0|*[!0-9]*)return 0;;esac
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
  sh "$SELF/policy/workflow/same-tree-force.sh" "$@"
}

case "${1:-}" in
  (stamp)
    [ $# -eq 1 ] || usage
    wfpath=$(workflow_path) || exit 0
    stamp "$wfpath";;
  (find) [ $# -eq 3 ] || usage; find_run "$2" "$3" ;;
  (eligibility) [ $# -eq 4 ] || usage; shift; eligibility "$@" ;;
  (find-for-run)
    [ $# -eq 6 ] || usage
    decision=$(eligibility "$2" "$3" "$4") || exit 2
    case "$decision" in reuse-eligible)find_run "$5" "$6";;build-required);;*)exit 2;;esac ;;
  (*) usage ;;
esac
