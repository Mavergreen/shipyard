#!/bin/sh
# platform: host-agnostic
#   usage: cut-release.sh REPO [--ref REF] [--if-needed] [--preflight ROOT PROPOSAL OBSERVED]
#          Cuts a release of Mavergreen/REPO by dispatching its release.yml on REF (default main), and
#          watches the run to its end. By default it asks for a publish: it passes whichever
#          publish-anyway input that release.yml declares (local_release, repackage or release) as
#          true, or dispatches plainly where it declares none. --if-needed dispatches plainly, so the
#          repo's own logic decides. Refuses while a run of release.yml on REF is queued or running.
#          --preflight evaluates a fresh lifecycle release proposal against the clean source checkout,
#          then confirms the GitHub repository and branch still match before dispatching. It checks the
#          returned run's commit since GitHub dispatch accepts a branch name, which can move.
#          Prints the tag and URL it published. Exit 0 when it published (or, with --if-needed, when the
#          run passed); 1 when the run failed, it refused, or a requested publish published nothing;
#          2 on a usage error. Needs gh, authenticated.
# spec: SKILL.md "Cutting a release"
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
org=Mavergreen
die() { echo "cut-release: $*" >&2; exit 1; }
usage() { echo "usage: cut-release.sh REPO [--ref REF] [--if-needed] [--preflight ROOT PROPOSAL OBSERVED]" >&2; exit 2; }
command -v gh >/dev/null 2>&1 || die "needs the gh CLI"
[ $# -ge 1 ] || usage
name=$1; shift
case "$name" in ''|*/*|.*|-*) usage ;; esac
ref=main; mode=publish; preflight_root=
while [ $# -gt 0 ]; do
  case "$1" in
    --ref) [ $# -ge 2 ] || usage; ref=$2; shift 2 ;;
    --if-needed) mode=if-needed; shift ;;
    --preflight)
      [ $# -ge 4 ] && [ -z "$preflight_root" ] && [ -n "$2" ] || usage
      preflight_root=$2; proposal=$3; observed=$4; shift 4 ;;
    *) usage ;;
  esac
done
repo="$org/$name"; wf=release.yml
poll="${CUT_RELEASE_POLL:-5}"

work=$(mktemp -d "${TMPDIR:-/tmp}/cut-release.XXXXXX")
trap 'rm -rf "$work"' EXIT

# spec: tests/cut-release.bats -- remeasure the proposal before using its GitHub target.
workflow_ref=$ref
planned_commit=
if [ -n "$preflight_root" ]; then
  [ -f "$proposal" ] && [ ! -L "$proposal" ] && [ -f "$observed" ] && [ ! -L "$observed" ] ||
    die "lifecycle preflight needs regular proposal and observation files"
  cp "$proposal" "$work/proposal" && cp "$observed" "$work/observed" ||
    die "could not copy lifecycle preflight inputs"
  if ! sh "$SELF/lifecycle-preflight.sh" --operation release --root "$preflight_root" \
      --proposal "$work/proposal" --observed "$work/observed" --out "$work/preflight"; then
    if [ -f "$work/preflight" ]; then
      awk -F '\t' '$1=="result" && ($3=="fail" || $3=="blocked") {print "  " $2 ": " $3}' "$work/preflight" >&2
    fi
    die "lifecycle preflight did not establish release readiness"
  fi
  preflight_value() {
    awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$work/preflight"
  }
  planned_commit=$(preflight_value revision)
  [ "$(preflight_value repository)" = "$repo" ] && [ "$(preflight_value ref)" = "refs/heads/$ref" ] ||
    die "lifecycle preflight selected a different repository or ref"
  [ "$(preflight_value base-revision)" = "$planned_commit" ] ||
    die "lifecycle preflight release commit must already be the observed branch commit"
  repo_id=$(gh api --method GET "repos/$repo" --jq '.id | tostring') ||
    die "could not verify repository identity for $repo"
  [ "$repo_id" = "$(preflight_value repository-id)" ] ||
    die "repository identity differs from lifecycle preflight for $repo"
  workflow_ref=$planned_commit
fi

# spec: tests/cut-release.bats -- parse the exact workflow on the selected ref with the native model.
gh api --method GET "repos/$repo/contents/.github/workflows/$wf" -f ref="$workflow_ref" \
  -H 'Accept: application/vnd.github.raw+json' > "$work/release.yml" ||
  die "could not read $repo's .github/workflows/$wf at $ref"
sh "$SELF/policy/workflow/model.sh" read "$work/release.yml" --out "$work/model" ||
  die "could not parse $repo's $wf at $ref"
field=$(awk -F '\t' -v mode="$mode" '
  $2=="$/on/workflow_dispatch" && ($1=="map" || ($1=="scalar" && $3=="null")) {dispatch=1}
  ($2=="$/on" || $2~/^[$]\/on\/[0-9]+$/) && $1=="scalar" && $3=="string" && $4=="workflow_dispatch" {dispatch=1}
  $1=="map" && $2~/^[$]\/on\/workflow_dispatch\/inputs\/(local_release|repackage|release)$/ {
   input=substr($2,length("$/on/workflow_dispatch/inputs/")+1)
   declared[input]=1
  }
  $1=="scalar" && $2~/^[$]\/on\/workflow_dispatch\/inputs\/(local_release|repackage|release)\/type$/ {
   input=$2;sub(/^[$]\/on\/workflow_dispatch\/inputs\//,"",input);sub(/\/type$/,"",input);type[input]=$4
  }
  END {
   if(!dispatch)exit 2
   if(mode=="if-needed")exit 0
   count=split("local_release repackage release", candidates, " ")
   for(i=1;i<=count;i++) {
    input=candidates[i]
    if(!declared[input])continue
    if(type[input]!="" && type[input]!="boolean" && type[input]!="string")exit 2
    print input;exit 0
   }
  }
' "$work/model") || die "$repo's $wf has no usable workflow_dispatch declaration or publish input"

# spec: tests/cut-release.bats -- a publish must have a newly observed release pointing at the submitted run's commit.
published_tags() {
  gh api --method GET "repos/$repo/releases" --paginate -F per_page=100 --jq '
    if type=="array" then .[] |
      if .draft==true then empty
      elif .draft==false and (.tag_name | type=="string") then .tag_name
      else error("invalid release metadata") end
    else error("invalid release list") end
  ' > "$work/tags" || return 1
  LC_ALL=C awk '
   $0!~/^[A-Za-z0-9][A-Za-z0-9._+\/-]*$/ || seen[$0]++ {bad=1}
   END{exit bad?1:0}
  ' "$work/tags" || return 1
  LC_ALL=C sort "$work/tags"
}
published_tags > "$work/before" || die "could not verify release tags before dispatch for $repo"

guard_status=0
inflight="$(sh "$SELF/policy/release-run-guard.sh" "$repo" "$ref")" || guard_status=$?
case "$guard_status" in
  0) ;;
  1) die "$repo's $wf already has a run on $ref that is not done; let it finish first:
$inflight" ;;
  *) die "could not verify the release run queue for $repo on $ref" ;;
esac
if [ -n "$planned_commit" ]; then
  branch_commit=$(gh api --method GET "repos/$repo/git/refs/heads/$ref" \
    --jq '.object | select(.type=="commit") | .sha') ||
    die "could not verify branch commit for $repo on $ref"
  [ "$branch_commit" = "$planned_commit" ] ||
    die "branch commit differs from lifecycle preflight for $repo on $ref"
  SHIPYARD_LIFECYCLE_NOW=$(date +%s) awk -f "$SELF/policy/lifecycle-frame.awk" \
    "$work/proposal" "$work/observed" > /dev/null ||
    die "lifecycle preflight observations expired before dispatch"
fi
# spec: tests/cut-release.bats -- bind the outcome to the run ID returned by the dispatch API.
set -- --method POST "repos/$repo/actions/workflows/$wf/dispatches" \
  -H 'X-GitHub-Api-Version: 2026-03-10' -f ref="$ref"
[ -z "$field" ] || set -- "$@" -f "inputs[$field]=true"
run=$(gh api "$@" --jq '.workflow_run_id') ||
  die "could not confirm the dispatch receipt for $repo on $ref; inspect its Actions runs"
case "$run" in
  ''|0*|*[!0-9]*)die "could not confirm the dispatch receipt for $repo on $ref; inspect its Actions runs";;
esac
if [ -n "$field" ];then
  echo "cut-release: dispatched $repo's $wf on $ref with $field=true"
else
  echo "cut-release: dispatched $repo's $wf on $ref"
fi
echo "cut-release: watching https://github.com/$repo/actions/runs/$run"
missing=0
while :;do
  if state=$(gh run view "$run" -R "$repo" --json status --jq .status);then
    case "$state" in
      completed)break;;
      queued|in_progress|requested|waiting|pending) ;;
      *)die "unreadable state for run $run: $state";;
    esac
    missing=0
    sleep "${CUT_RELEASE_WAIT:-60}"
  else
    missing=$((missing + 1))
    [ "$missing" -lt 24 ] || die "could not observe run $run: https://github.com/$repo/actions/runs/$run"
    sleep "$poll"
  fi
done
concl="$(gh run view "$run" -R "$repo" --json conclusion --jq .conclusion)" || die "could not read run $run's conclusion"
if [ "$concl" != success ]; then
  gh run view "$run" -R "$repo" --json jobs \
    --jq '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped") | "  \(.name): \(.conclusion)"' >&2 || :
  die "run $run ended $concl: https://github.com/$repo/actions/runs/$run"
fi

if [ -n "$planned_commit" ]; then
  run_commit=$(gh run view "$run" -R "$repo" --json headSha --jq .headSha) ||
    die "could not read run $run's commit"
  [ "$run_commit" = "$planned_commit" ] ||
    die "run $run used a different commit from lifecycle preflight"
fi

published_tags > "$work/after" || die "could not verify release tags after run $run"
LC_ALL=C comm -13 "$work/before" "$work/after" > "$work/new-tags"
if [ ! -s "$work/new-tags" ];then
  [ "$mode" = if-needed ] && { echo "cut-release: run $run passed and published nothing: none was needed";exit 0; }
  die "run $run passed but published nothing; read the run's ver job for why"
fi

if [ -z "$planned_commit" ]; then
  run_commit=$(gh run view "$run" -R "$repo" --json headSha --jq .headSha) ||
    die "could not read run $run's commit"
fi
valid_sha() {
  case "${#1}" in 40|64);;*)return 1;;esac
  case "$1" in *[!0-9a-f]*)return 1;;esac
}
valid_sha "$run_commit" || die "invalid commit for run $run"
tag_commit() {
  tagged=$(gh api "repos/$repo/git/ref/tags/$1" --jq '.object | "\(.type) \(.sha)"') || return 1
  depth=0
  while [ "$depth" -lt 8 ];do
    kind=${tagged%% *};target=${tagged#* }
    valid_sha "$target" || return 1
    case "$kind" in
      commit)printf '%s\n' "$target";return 0;;
      tag)tagged=$(gh api "repos/$repo/git/tags/$target" --jq '.object | "\(.type) \(.sha)"') || return 1;;
      *)return 1;;
    esac
    depth=$((depth + 1))
  done
  return 1
}
matched=
while IFS= read -r tag;do
  target=$(tag_commit "$tag") || die "could not verify commit for newly published tag $tag"
  [ "$target" = "$run_commit" ] || continue
  [ -z "$matched" ] || die "more than one new release matches the run commit $run_commit"
  matched=$tag
done < "$work/new-tags"
if [ -n "$matched" ];then
  echo "cut-release: released $matched: https://github.com/$repo/releases/tag/$matched"
  exit 0
fi
die "new release metadata does not match the run commit $run_commit"
