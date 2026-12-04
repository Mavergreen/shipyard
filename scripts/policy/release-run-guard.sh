#!/bin/sh
# platform: host-agnostic
# spec: tests/cut-release.bats -- an exact read of all active states is required immediately before a scoped dispatch.
set -eu
[ "$#" = 2 ] && [ -n "$2" ] || exit 2
repo=$1;ref=$2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
printf '%s\n' "$repo" | awk -v github_repository_query=name -f "$SELF/github-repository.awk" > /dev/null || exit 2
for status in queued in_progress requested waiting pending;do
 records=$(gh api --method GET --paginate "repos/$repo/actions/workflows/release.yml/runs" \
    -f branch="$ref" -f status="$status" -F per_page=100 --jq '
    if (.total_count | type) == "number" and (.workflow_runs | type) == "array"
    then "total \(.total_count)", (.workflow_runs[] | "run \(.id) \(.status)")
    else error("invalid workflow run inventory") end
 ') || exit 2
 observed=$(printf '%s\n' "$records" | LC_ALL=C awk -v state="$status" '
  $1=="total" && NF==2 && $2~/^(0|[1-9][0-9]*)$/ {
   if(totals && expected!=$2)bad=1
   expected=$2;totals++;next
  }
  $1=="run" && NF==3 && $2~/^[1-9][0-9]*$/ && $3==state && !seen[$2]++ {
   runs[++count]=$2 " " $3;next
  }
  {bad=1}
  END {
   if(!totals || count+0!=expected+0 || bad)exit 2
   for(i=1;i<=count;i++)print runs[i]
  }
 ') || exit 2
 if [ -n "$observed" ];then
  printf '%s\n' "$observed"
  exit 1
 fi
done
