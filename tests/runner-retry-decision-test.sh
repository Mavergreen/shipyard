#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A gate job no runner took is retried once"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/runner-retry-decision.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/runner-retry-decision.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
want() {   # $1 = expected stdout, $2 = what it proves; further args after the jobs file
  _w="$1"; _why="$2"; shift 2
  _o="$(sh "$S" "$w/jobs" "$@")" || { echo "FAIL: $_why: exited non-zero"; bad=1; return; }
  [ "$_o" = "$_w" ] || { echo "FAIL: $_why: want '$_w', got '$_o'"; bad=1; }
}
cat > "$w/jobs" <<'J'
{"name":"build","conclusion":"success","steps":[{"name":"a"}]}
{"name":"modern-smoke","conclusion":"cancelled","steps":[]}
{"name":"on-apple-silicon","conclusion":"cancelled","steps":[]}
{"name":"publish","conclusion":"skipped","steps":[]}
{"name":"retry / retry","conclusion":null,"steps":[{"name":"x"}]}
J
want "RETRY=modern-smoke, on-apple-silicon" "jobs cancelled with no step run are runner losses" refs/heads/main push someone
want "SKIP=not-main" "only main publishes" refs/pull/3/merge pull_request someone
want "SKIP=already-retried" "a run the retry dispatched is not retried again" refs/heads/main workflow_dispatch 'github-actions[bot]'
want "RETRY=modern-smoke, on-apple-silicon" "a maintainer's dispatch is retried" refs/heads/main workflow_dispatch someone
cat > "$w/jobs" <<'J'
{"name":"modern-smoke","conclusion":"cancelled","steps":[{"name":"Set up job"}]}
{"name":"on-target","conclusion":"failure","steps":[{"name":"Set up job"}]}
J
want "SKIP=no-runner-loss" "a job cancelled after it started, or one that failed, is not a runner loss" refs/heads/main push someone
printf 'not json\n' > "$w/jobs"
if sh "$S" "$w/jobs" refs/heads/main push someone >/dev/null 2>&1; then echo "FAIL: unreadable jobs must exit 1"; bad=1; fi
D="$here/../scripts/runner-retry-still-due.sh"
due() {   # $1 = expected stdout, $2 = what it proves; further args
  _w="$1"; _why="$2"; shift 2
  _o="$(sh "$D" "$@")" || { echo "FAIL: $_why: exited non-zero"; bad=1; return; }
  [ "$_o" = "$_w" ] || { echo "FAIL: $_why: want '$_w', got '$_o'"; bad=1; }
}
printf '{"id":7,"status":"in_progress"}\n{"id":5,"status":"completed"}\n' > "$w/runs"
due "GO" "main still at the run's commit and no other run for it: re-dispatch" aaa aaa "$w/runs" 7
due "SKIP=main moved to bbb; its own run publishes" "main moved: the newer run publishes" aaa bbb "$w/runs" 7
printf '{"id":7,"status":"in_progress"}\n{"id":9,"status":"queued"}\n' > "$w/runs"
due "SKIP=run 9 for aaa is queued" "another run for the commit is queued: never double up" aaa aaa "$w/runs" 7
[ "$bad" -eq 0 ] || exit 1
echo "PASS: runner-retry-decision"
