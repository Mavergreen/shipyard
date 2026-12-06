#!/bin/sh
# platform: host-agnostic
# spec: tests/check-family-conventions-9-test.sh -- legacy version-check uses the native job, runner and direct reusable-call facts.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/legacy-version-gate.XXXXXX")
trap 'rm -rf "$w"' EXIT
read_workflow() {
 rm -f "$2.model"
 sh "$SELF/model.sh" read "$1" --out "$2.model" &&
 sh "$SELF/../structured/bind-source.sh" "$2.model" "$1" yaml &&
 sh "$SELF/macos-jobs.sh" --platforms "$1" > "$2.platform" &&
 awk -v entry="$3" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
  -f "$SELF/legacy-version-gate-facts.awk" "$2.model" > "$2.facts"
}
read_workflow "$1" "$w/entry" 1 || exit 2
awk -v rule=legacy-check-29 -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
 -f "$SELF/target-gap.awk" "$w/entry.model" > "$w/roles" || exit 2
: > "$w/callers"
tab=$(printf '\t')
while IFS="$tab" read -r kind job target;do
 [ "$kind" = local ] && [ -f "$target" ] || continue
 read_workflow "$target" "$w/callee" 0 || exit 2
 awk -F '\t' -v caller="$job" '
  $1~/^(mac|direct-publisher)$/ && !seen[$1]++ {print $1 "\t" caller}
 ' "$w/callee.platform" "$w/callee.facts" >> "$w/callers"
done < "$w/roles"
awk -F '\t' '
 function reaches_version(start, queue,seen,head,tail,i,node,prerequisite) {
  tail=1;queue[tail]=start;seen[start]=1
  for(head=1;head<=tail;head++) {
   node=queue[head]
   for(i=1;i<=degree[node];i++) {
    prerequisite=needs[node,i]
    if(!(prerequisite in registered) || seen[prerequisite]++)continue
    if(prerequisite=="version-check")return 1
    queue[++tail]=prerequisite
   }
  }
  return 0
 }
 $1=="job" {jobs[++count]=$2;registered[$2]=1}
 $1=="needs" {needs[$2,++degree[$2]]=$3}
 $1=="publisher" {publisher[$2]=1;named++}
 $1=="direct-publisher" {manual[$2]=1}
 $1=="mac" {mac[$2]=1}
 $1=="linux" {linux[$2]=1}
 $1=="version-runner" {runner_labels=$2}
 $1=="version-finding" {version_findings[++issues]=$2 ($3==""?"":" " $3)}
 END {
  if(!("version-check" in registered))print "missing"
  else {
   if(!linux["version-check"])print "offlinux",runner_labels
   for(i=1;i<=issues;i++)print version_findings[i]
  }
  if(!named && ("publish" in registered))publisher["publish"]=1
  for(i=1;i<=count;i++)if((jobs[i] in manual) && !(jobs[i] in publisher))print "publisher",jobs[i]
  for(i=1;i<=count;i++) {
   job=jobs[i]
   if(job=="version-check")continue
   if(job in publisher)kind="publish"
   else if(job in mac)kind="mac"
   else continue
   if(!reaches_version(job))print kind,job
  }
 }' "$w/roles" "$w/entry.facts" "$w/entry.platform" "$w/callers"
