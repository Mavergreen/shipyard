#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-pin-bot-token-test.sh -- source-bound permissions and checked-pin handoff without executing workflow code.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
POLICY=$SELF/..
[ "$#" = 2 ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/pin-bot-token.XXXXXX");evidence_work=$w
trap 'rm -rf "$w"' EXIT
workflow_report() {
 [ -f "$1" ] && [ ! -L "$1" ] || return 2
 sh "$SELF/model.sh" read "$1" --out "$w/model" &&
  sh "$POLICY/structured/bind-source.sh" "$w/model" "$1" yaml || return 2
 rc=0
 awk -f "$SELF/pin-bot-token.awk" "$w/model" > "$w/wiring" || rc=$?
 sh "$POLICY/format.sh" validate "$w/wiring" || return 2
 return "$rc"
}
case "$1" in
 --workflow)
  status=0;workflow_report "$2" || status=$?
  [ "$status" != 2 ] || exit 2
  cat "$w/wiring"
  exit "$status";;
 --root)[ -d "$2" ] || exit 2;;
 *)exit 2;;
esac
root=$(CDPATH='' cd "$2" && pwd -P)
evidence_root=$root
. "$POLICY/test-evidence-library.sh"
evidence_prepare_path || exit 2
sh "$POLICY/snapshot.sh" --root "$root" --out "$w/source" || exit 2
snapshot_sha=$(evidence_hash "$w/source") || exit 2
workflow=.github/workflows/pins-bot.yml
field() { printf '%s' "$1" | sh "$POLICY/format.sh" encode; }
blocked() { printf '%s\n' "$1";return 2; }
verify_root() {
 origin=$(sh "$POLICY/git-read.sh" "$root" github-repository) ||
  { blocked 'the reviewed Swift pins repository origin is unavailable';return 2; }
 if [ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" != mavergreen/swift ];then
  blocked 'this tracked token separation check supports the reviewed Swift repository'
  return 2
 fi
 sh "$POLICY/freeze-input.sh" "$root" "$w/source" "$workflow" "$w/workflow.yml" ||
  { blocked 'the tracked pins workflow is unavailable';return 2; }
 sh "$POLICY/freeze-input.sh" "$root" "$w/source" scripts/pins-bot.sh "$w/writer" ||
  { blocked 'the tracked local-only pins writer is unavailable';return 2; }
 # spec: tests/fixtures/policy/pin-bot/swift-writer.source -- the reviewed Swift apply branch writes pins.env and performs no upstream fetch.
 writer_sha=$(evidence_hash "$w/writer") || return 2
 [ "$writer_sha" = 15caa0c115ee0a8199a0e4bf8269003a00dfb08597c5f3cfc5e20e266b13ea07 ] ||
  { blocked 'the tracked pins writer differs from the reviewed local apply recipe';return 2; }
 sh "$POLICY/freeze-input.sh" "$root" "$w/source" pins.env "$w/pins" ||
  { blocked 'the writer destination is unavailable as a tracked regular pins.env';return 2; }
 workflow_report "$w/workflow.yml"
}
status=0
verify_root > "$w/detail" || status=$?
if ! sh "$POLICY/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/source" "$w/after";then
 status=2
 echo 'tracked pins workflow or writer inputs changed during verification' > "$w/detail"
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\ttracked-pins-bot-token-wiring\nidentity\texecution-authority\tnone\n'
 printf 'identity\tsource-snapshot-sha256\t%s\n' "$snapshot_sha"
 case "$status" in
  0|1)
   printf 'identity\twriter-source-sha256\t%s\n' "$writer_sha"
   awk -F '\t' '$1=="result" || ($1=="identity" && $2=="input-sha256") {print}' "$w/wiring";;
  *)
   status=2
   detail=$(cat "$w/detail")
   [ -n "$detail" ] || detail='the tracked Swift workflow could not be verified'
   printf 'result\tpin-bot-token-separated\tblocked\t%s\t%s\t%s\n' "$workflow" "$(field "$detail")" \
    "$(field 'restore the reviewed workflow, local writer and tracked pin data')";;
 esac
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$POLICY/format.sh" validate "$w/report"
cat "$w/report"
exit "$status"
