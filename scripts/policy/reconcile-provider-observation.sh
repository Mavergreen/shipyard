#!/bin/sh
# platform: host-agnostic
#   usage: reconcile-provider-observation.sh --root ROOT --request REQUEST [--stub-transcript FIXTURE] --out NEW_REPORT
# spec: tests/policy-reconcile-provider-observation-test.sh -- the fixture transport has no authenticated provider or execution authority.
set -eu
LC_ALL=C;export LC_ALL
umask 077
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;request=;transcript=;out=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in
  --root)root=$2;;
  --request)request=$2;;
  --stub-transcript)transcript=$2;;
  --out)out=$2;;
  *)exit 2;;
 esac
 shift 2
done
[ -d "$root" ] && [ -n "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P)
out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/reconcile-provider-observation.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
safe() {
 env -i PATH="$PATH" LC_ALL=C TZ=UTC TMPDIR="$w" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_NO_REPLACE_OBJECTS=1 "$@"
}
record() {
 verdict=$1;reason=$2
 printf 'result\treconcile-provider-observation\t%s\t.\t%s\t-\n' "$verdict" "$reason" >> "$w/report"
 printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
 sh "$SELF/format.sh" validate "$w/report"
 pending=$(mktemp "$out.pending.XXXXXX")
 cp "$w/report" "$pending"
 [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
 mv "$pending" "$out";pending=
}
blocked() { record blocked "$1";exit 2; }
identity() { printf 'identity\t%s\t%s\n' "$1" "$2" >> "$w/report"; }
input_model() {
 case "$1" in /*);;*)set -- "./$1" "$2";;esac
 [ -f "$1" ] && [ ! -L "$1" ] && cp "$1" "$w/$2.json" &&
  safe sh "$SELF/structured/read.sh" read-json "$w/$2.json" --out "$w/$2.model"
}
request_field() { awk -F '\t' -v key="$1" '$1==key {print $2}' "$w/expected"; }
hash_file() { shasum -a 256 < "$1" > "$w/hash" && read -r digest rest < "$w/hash" && printf '%s\n' "$digest"; }
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
identity scope reconcile-provider-observation
identity execution-authority none
[ -n "$transcript" ] || blocked 'authenticated provider observation is unsupported in this prototype'
identity evidence-kind stub-transcript
input_model "$request" request > "$w/parser.log" 2>&1 || blocked 'reconcile request cannot be decoded'
awk -v mode=request -f "$SELF/github-repository.awk" -f "$SELF/reconcile-provider-observation.awk" "$w/request.model" > "$w/expected" 2> "$w/parser.log" ||
 blocked 'reconcile request identity is invalid'
expected_repo=$(request_field repository);expected_sha=$(request_field sha);expected_ref=$(request_field ref)
actual_root=$(safe sh "$SELF/repository-root.sh" "$root" 2> "$w/git.log") || blocked 'checkout identity differs'
actual_repo=$(safe sh "$SELF/git-read.sh" "$root" github-repository 2> "$w/git.log") || blocked 'checkout identity differs'
actual_sha=$(safe sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD 2> "$w/git.log") || blocked 'checkout identity differs'
[ "$root" = "$actual_root" ] && [ "$actual_sha" = "$expected_sha" ] &&
 printf '%s\n%s\n' "$actual_repo" "$expected_repo" | awk 'NR==1 {one=tolower($0)} NR==2 {same=tolower($0)==one} END{exit !(NR==2 && same)}' ||
 blocked 'checkout identity differs'
safe sh "$SELF/git-read.sh" "$root" proposed-branch-ref "$expected_ref" > "$w/git.log" 2>&1 || blocked 'checkout identity differs'
input_model "$transcript" transcript > "$w/parser.log" 2>&1 || blocked 'provider transcript cannot be decoded'
rc=0
awk -v mode=transcript -f "$SELF/github-repository.awk" -f "$SELF/reconcile-provider-observation.awk" "$w/expected" "$w/transcript.model" > "$w/counts" 2> "$w/parser.log" || rc=$?
case "$rc" in
 0);;
 2)blocked 'provider request identity differs';;
 3)blocked 'provider traversal is incomplete';;
 4)blocked 'provider release records are invalid';;
 *)blocked 'provider transcript cannot be decoded';;
esac
actual_sha=$(safe sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD 2> "$w/git.log") || blocked 'checkout identity differs'
current_repo=$(safe sh "$SELF/git-read.sh" "$root" github-repository 2> "$w/git.log") || blocked 'checkout identity differs'
[ "$actual_sha" = "$expected_sha" ] && [ "$current_repo" = "$actual_repo" ] || blocked 'checkout identity differs'
IFS="$(printf '\t')" read -r pages published < "$w/counts"
for field in repository repository_id owner_id account_id ref sha run_id run_attempt;do
 identity "$field" "$(request_field "$field")"
done
identity request-sha256 "$(hash_file "$w/request.json")"
identity transcript-sha256 "$(hash_file "$w/transcript.json")"
identity page-count "$pages"
identity terminal-page-observed true
identity published-release-count "$published"
record pass 'stub response traversal is complete'
