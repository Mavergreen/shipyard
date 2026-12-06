#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-pull-check-report-test.sh -- check complete supplied Fleet evidence using the native structured reader.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
mode=$1;shift
case "$mode:$#" in pull-check-report:11|pull-build-report:15);;*)exit 2;;esac
[ "$2:$4:$6:$8:${10}" = --repo:--pull-request:--expected-head:--expected-base:--check-context ] || exit 2
repository=$(printf '%s\n' "$3" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
case "$5" in ''|0*|*[!0-9]*)exit 2;;esac
case "$7$9" in *[!0123456789abcdef]*)exit 2;;esac
[ "${#7}" = 40 ] && [ "${#9}" = 40 ] && [ -n "${11}" ] || exit 2
encoded_context=$(printf '%s' "${11}" | sh "$SELF/format.sh" encode) || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/pull-check-report.XXXXXX");trap 'rm -rf "$w"' EXIT
workflow_sha=;encoded_step=
prepare_workflow() {
 cp "$workflow_source" "$w/workflow.yml" &&
 sh "$SELF/workflow/model.sh" read "$w/workflow.yml" --out "$w/workflow.tsv" &&
 sh "$SELF/structured/bind-source.sh" "$w/workflow.tsv" "$w/workflow.yml" yaml &&
 sh "$SELF/workflow/model.sh" applicable --model "$w/workflow.tsv" --event pull_request \
  --ref "refs/pull/$5/merge" --base-ref refs/heads/main --default-ref refs/heads/main > "$w/applicable" &&
 awk -F '\t' '$1=="applicable" && $2=="yes" {n++} END{exit n!=1}' "$w/applicable" &&
 CHECK_REPORT_CONTEXT=$encoded_context CHECK_REPORT_STEP=$encoded_step \
  awk -f "$SELF/pull-build-source.awk" "$w/workflow.tsv" &&
 shasum -a 256 < "$w/workflow.yml" > "$w/workflow.hash" &&
 read -r workflow_sha rest < "$w/workflow.hash"
}
if [ "$mode" = pull-build-report ];then
 [ "${12}:${14}" = --workflow-source:--build-step ] && [ -f "${13}" ] && [ -n "${15}" ] || exit 2
 case "${13}" in /*)workflow_source=${13};;*)workflow_source=$PWD/${13};;esac
 encoded_step=$(printf '%s' "${15}" | sh "$SELF/format.sh" encode) || exit 2
 prepare_workflow "$@" || workflow_sha=
fi
cat > "$w/input"
sh "$SELF/structured/read.sh" read-json "$w/input" --out "$w/model" || exit 2
awk -f "$SELF/structured/validate.awk" "$w/model" || exit 2
sh "$SELF/structured/bind-source.sh" "$w/model" "$w/input" json || exit 2
shasum -a 256 < "$w/input" > "$w/hash"
read -r input_sha rest < "$w/hash"
rc=0
CHECK_REPORT_CONTEXT=$encoded_context CHECK_REPORT_STEP=$encoded_step awk -v repository="$repository" \
 -v pull="$5" -v head="$7" -v base="$9" -v mode="$mode" -v workflow_sha="$workflow_sha" \
 -v input_sha="$input_sha" -v policy_sha="$1" -f "$SELF/pull-check-report.awk" "$w/model" > "$w/report" || rc=$?
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$rc"
