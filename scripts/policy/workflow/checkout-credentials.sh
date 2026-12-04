#!/bin/sh
# platform: host-agnostic
#   usage: checkout-credentials.sh --root ROOT
# spec: tests/policy-checkout-credentials-test.sh -- run the authored workflow rule against a source-bound checkout without running any action.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" = 2 ] && [ "$1" = --root ] && [ -d "$2" ] || exit 2
root=$(CDPATH='' cd "$2" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-checkout-credentials.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/snapshot.sh" --root "$root" --out "$w/snapshot" || exit 2
sh "$SELF/rules/workflow.sh" checkout-credentials-scoped --root "$root" --snapshot "$w/snapshot" --kind auto > "$w/result" || exit 2
sh "$SELF/format.sh" validate "$w/result" || exit 2
status=0
awk -F '\t' '
 $1!="schema" && $1!="end" && $1!="result" {bad=1}
 $1=="result" {
  seen++;if($2!="checkout-credentials-scoped")bad=1
  if($3=="blocked")blocked=1
  if($3=="fail")failed=1
 }
 END{exit (bad || !seen || blocked) ? 2 : (failed ? 1 : 0)}
' "$w/result" || status=$?
shasum -a 256 < "$w/snapshot" > "$w/hash"
read -r snapshot_hash rest < "$w/hash"
policy_hash=$(sh "$SELF/code-digest.sh") || exit 2
awk -F '\t' -v source="$snapshot_hash" -v policy="$policy_hash" '
 $1=="schema" {
  print
  print "identity\tcheckout-source-sha256\t" source
  print "identity\tpolicy-code-sha256\t" policy
  next
 }
 $1=="end" {print "end\t" ($2+2);next}
 {print}
' "$w/result" > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
