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
# spec: scripts/runner-retry-decision.sh --capacity -- a loss GitHub's own annotation calls a capacity shortfall is
#       retried at 10, 30 and 90 minutes, at most 3 times per lineage (the bot's dispatches since the last run anyone
#       else started for the commit); anything else, an annotation it cannot read included, keeps the single retry
cat > "$w/jobs" <<'J'
{"id":101,"name":"build","conclusion":"success","steps":[{"name":"a"}]}
{"id":102,"name":"modern-smoke","conclusion":"cancelled","steps":[]}
J
NA='The job was not acquired by Runner of type hosted even after multiple attempts'
printf '{"id":102,"name":"modern-smoke","annotations":["%s","Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times."]}\n' "$NA" > "$w/cap"
printf '{"id":102,"name":"modern-smoke","annotations":["The operation was canceled."]}\n' > "$w/other"
B='github-actions[bot]'
run() { printf '{"id":%s,"event":"%s","triggering_actor":"%s","created_at":"2026-12-24T%s:00:00Z"}\n' "$1" "$2" "$3" "$4"; }
{ run 1 push someone 09; } > "$w/r0"
{ run 1 push someone 09; run 2 workflow_dispatch "$B" 10; } > "$w/r1"
{ run 1 push someone 09; run 2 workflow_dispatch "$B" 10; run 3 workflow_dispatch "$B" 11; } > "$w/r2"
{ run 1 push someone 09; run 2 workflow_dispatch "$B" 10; run 3 workflow_dispatch "$B" 11; run 4 workflow_dispatch "$B" 13; } > "$w/r3"
{ run 1 push someone 09; run 2 workflow_dispatch "$B" 10; run 3 workflow_dispatch "$B" 11; run 4 workflow_dispatch someone 12; run 5 workflow_dispatch "$B" 13; } > "$w/rreset"
capwant() {  # $1 = expected stdout (lines joined by |), $2 = why, $3 = annotations, $4 = runs, $5 = run id, $6 = event, $7 = actor
  _o="$(sh "$S" --capacity "$3" "$4" "$5" "$w/jobs" refs/heads/main "$6" "$7" 2>"$w/err" | tr '\n' '|')" || { echo "FAIL: $2: exited non-zero"; bad=1; return; }
  [ "$_o" = "$1|" ] || { echo "FAIL: $2: want '$1', got '$_o' ($(cat "$w/err"))"; bad=1; }
}
capwant "RETRY=modern-smoke|WAIT=600" "capacity, first loss: retried in 10 minutes" "$w/cap" "$w/r0" 1 push someone
capwant "RETRY=modern-smoke|WAIT=1800" "capacity, the first retry lost too: again in 30 minutes" "$w/cap" "$w/r1" 2 workflow_dispatch "$B"
capwant "RETRY=modern-smoke|WAIT=5400" "capacity, the second retry lost too: again in 90 minutes" "$w/cap" "$w/r2" 3 workflow_dispatch "$B"
capwant "SKIP=capacity-cap: 3 retries, and GitHub still reports \"$NA\"" "capacity, the third retry lost too: the cap, naming the annotation" "$w/cap" "$w/r3" 4 workflow_dispatch "$B"
capwant "RETRY=modern-smoke|WAIT=1800" "a run anyone else starts begins a new lineage" "$w/cap" "$w/rreset" 5 workflow_dispatch "$B"
capwant "RETRY=modern-smoke|WAIT=600" "the lineage counts only runs up to this one" "$w/cap" "$w/r3" 1 push someone
capwant "SKIP=already-retried" "an unrelated loss keeps the single retry: the bot's run is not retried" "$w/other" "$w/r1" 2 workflow_dispatch "$B"
capwant "RETRY=modern-smoke" "an unrelated loss keeps the single retry: a first loss is retried, with no WAIT line" "$w/other" "$w/r0" 1 push someone
cat > "$w/jobs" <<'J'
{"id":102,"name":"modern-smoke","conclusion":"cancelled","steps":[]}
{"id":103,"name":"on-apple-silicon","conclusion":"cancelled","steps":[]}
J
capwant "SKIP=already-retried" "annotations that omit a lost job fall back to the single retry" "$w/cap" "$w/r1" 2 workflow_dispatch "$B"
grep -q "cannot read the annotations of on-apple-silicon" "$w/err" || { echo "FAIL: an omitted job must be named on stderr: $(cat "$w/err")"; bad=1; }
printf '{"id":102,"name":"modern-smoke","annotations":["%s"]}\n{"id":103,"name":"on-apple-silicon","annotations":["The operation was canceled."]}\n' "$NA" > "$w/capmix"
capwant "SKIP=already-retried" "one loss without the annotation keeps the single retry for the run" "$w/capmix" "$w/r1" 2 workflow_dispatch "$B"
printf '{"id":102,"name":"modern-smoke","annotations":["%s"]}\n{"id":103,"name":"on-apple-silicon","annotations":["%s"]}\n' "$NA" "$NA" > "$w/cap2"
capwant "RETRY=modern-smoke, on-apple-silicon|WAIT=1800" "every loss with the annotation" "$w/cap2" "$w/r1" 2 workflow_dispatch "$B"
capwant "SKIP=already-retried" "annotations that cannot be read (an API error) fall back to the single retry, never more" "$w/none" "$w/r1" 2 workflow_dispatch "$B"
grep -q 'cannot read' "$w/err" || { echo "FAIL: the fallback says why on stderr: $(cat "$w/err")"; bad=1; }
printf 'not json\n' > "$w/badruns"
capwant "SKIP=already-retried" "runs that cannot be read fall back to the single retry" "$w/cap2" "$w/badruns" 2 workflow_dispatch "$B"
capwant "SKIP=already-retried" "a run id the runs do not list falls back to the single retry" "$w/cap2" "$w/r1" 99 workflow_dispatch "$B"
cp "$w/jobs" "$w/jobs.good"; printf 'not json\n' > "$w/jobs"
capwant "SKIP=already-retried" "a bot run whose jobs cannot be read is not retried, with --capacity too" "$w/cap2" "$w/r1" 2 workflow_dispatch "$B"
if sh "$S" --capacity "$w/cap2" "$w/r0" 1 "$w/jobs" refs/heads/main push someone >/dev/null 2>&1; then echo "FAIL: unreadable jobs on a first run must exit 1 with --capacity too"; bad=1; fi
cp "$w/jobs.good" "$w/jobs"
_o="$(sh "$S" --capacity "$w/cap2" "$w/r0" 1 "$w/jobs" refs/pull/3/merge pull_request someone 2>&1)" || :
[ "$_o" = SKIP=not-main ] || { echo "FAIL: --capacity never retries off main: got '$_o'"; bad=1; }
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
