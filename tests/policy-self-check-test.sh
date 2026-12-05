#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- the shared local/CI suite runs implemented checkout contracts against Shipyard's actual source, alongside the retained legacy family gate.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-self-check.XXXXXX");trap 'rm -rf "$w"' EXIT
rc=0
sh "$here/scripts/policy-check.sh" --root "$here" --format records > "$w/report" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: Shipyard source checkout contracts returned $rc";cat "$w/report" "$w/error";exit 1; }
sh "$here/scripts/policy/format.sh" validate "$w/report"
awk -F '\t' '
 $1=="result" {n++;if($3!~/^(pass|not-applicable|exempt-with-record)$/)bad=1}
 $1=="summary" {summaries++;if($3!="checkout" || $4<1)bad=1}
 $1=="result" && $2=="self-policy-tested" && $3=="pass" {self_policy++}
 END{exit bad || !n || summaries!=1 || self_policy!=1}
' "$w/report" || { echo 'FAIL: incomplete source checkout result';exit 1; }
printf 'PASS: policy-self-check\n'
