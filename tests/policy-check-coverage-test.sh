#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/remote.sh -- check coverage requires complete current-head success for every required context and its configured App identity.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/check-coverage.XXXXXX");trap 'rm -rf "$w"' EXIT
run() {
 want=$1;name=$2;input=$3
 rc=0;printf '%s' "$input" | sh "$here/scripts/policy/remote.sh" check-coverage > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";exit 1; }
 if [ "$want" = 2 ];then [ ! -s "$w/out" ];else grep '^end' "$w/out" >/dev/null;fi
}
base='{"head_sha":"abc","complete":true,"required":[{"name":"gate","app_id":42}],"checks":[{"name":"gate","head_sha":"abc","app_id":42,"status":"completed","conclusion":"success"}],"statuses":[]}'
run 0 successful-required "$base"
run 1 missing-required '{"head_sha":"abc","complete":true,"required":[{"name":"gate","app_id":42}],"checks":[],"statuses":[{"context":"other","state":"success"}]}'
run 1 wrong-app "$(printf '%s' "$base" | sed 's/"app_id":42,"status"/"app_id":99,"status"/')"
run 1 wrong-head "$(printf '%s' "$base" | sed 's/"head_sha":"abc","app_id"/"head_sha":"old","app_id"/')"
run 1 skipped-required "$(printf '%s' "$base" | sed 's/"conclusion":"success"/"conclusion":"skipped"/')"
run 1 pending-required "$(printf '%s' "$base" | sed 's/"status":"completed"/"status":"in_progress"/')"
run 1 status-cannot-impersonate-app '{"head_sha":"abc","complete":true,"required":[{"name":"gate","app_id":42}],"checks":[],"statuses":[{"context":"gate","state":"success"}]}'
run 0 unbound-status '{"head_sha":"abc","complete":true,"required":[{"name":"gate","app_id":null}],"checks":[],"statuses":[{"context":"gate","state":"success"}]}'
run 1 status-failure-also-counts '{"head_sha":"abc","complete":true,"required":[{"name":"gate","app_id":null}],"checks":[{"name":"gate","head_sha":"abc","app_id":42,"status":"completed","conclusion":"success"}],"statuses":[{"context":"gate","state":"failure"}]}'
run 2 incomplete "$(printf '%s' "$base" | sed 's/"complete":true/"complete":false/')"
run 2 empty-requirements '{"head_sha":"abc","complete":true,"required":[],"checks":[],"statuses":[]}'
run 2 malformed '{"head_sha":"abc","head_sha":"abc"}'
printf 'PASS: policy-check-coverage\n'
