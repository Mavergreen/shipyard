#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-applicable-test.sh -- bind trigger decisions to a complete model and exact supplied path context.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
model=;event=;ref=;base_ref=;default_ref=;paths=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --model)model=$2;;--event)event=$2;;--ref)ref=$2;;--base-ref)base_ref=$2;;--default-ref)default_ref=$2;;--paths)paths=$2;;*)exit 2;;esac
 shift 2
done
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-applies.XXXXXX");trap 'rm -rf "$w"' EXIT
invalid() {
 printf 'schema\tshipyard-workflow-applicability/v1\napplicable\tcannot-verify\tinvalid or incomplete model/context\nend\t1\n'
 exit 2
}
[ -f "$model" ] && cp "$model" "$w/model" || invalid
tr -d '\000' < "$w/model" > "$w/nonul";cmp -s "$w/model" "$w/nonul" || invalid
awk -f "$SELF/../structured/validate.awk" "$w/model" || invalid
paths_sha=-
: > "$w/paths"
if [ -n "$paths" ];then
 [ -f "$paths" ] && cp "$paths" "$w/paths" || invalid
 tr -d '\000' < "$w/paths" > "$w/nonul";cmp -s "$w/paths" "$w/nonul" || invalid
 awk 'length($0)==0 || $0 ~ /^[\/]|[\r\t]/ || $0 ~ /(^|\/)\.\.?(\/|$)/ {bad=1} END {exit bad?2:0}' "$w/paths" || invalid
 shasum -a 256 < "$w/paths" > "$w/hash";read -r paths_sha rest < "$w/hash"
fi
# platform: awk -v interprets backslashes; ENVIRON preserves the caller-provided bytes.
SHIPYARD_QUERY_EVENT=$event SHIPYARD_QUERY_REF=$ref SHIPYARD_QUERY_BASE=$base_ref SHIPYARD_QUERY_DEFAULT=$default_ref \
 awk -v model="$w/model" -v paths_sha="$paths_sha" -f "$SELF/filter-pattern.awk" -f "$SELF/applicable.awk" "$w/model" "$w/paths"
