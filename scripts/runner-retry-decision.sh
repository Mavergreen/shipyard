#!/bin/sh
# platform: host-agnostic
#   usage: runner-retry-decision.sh [--capacity ANNOTATIONS RUNS RUN_ID] JOBS GITHUB_REF EVENT TRIGGERING_ACTOR
#          JOBS is this run attempt's jobs, one JSON object per line (gh api .../attempts/N/jobs --jq
#          '.jobs[]'). stdout: RETRY=<job, job> when a job ended cancelled with no step run (no runner ever
#          took it), else SKIP=<not-main|already-retried|no-runner-loss>. Exit 1 on unreadable input.
#          --capacity: ANNOTATIONS holds, for each job JOBS lists as cancelled with no step run, one JSON
#          object per line, {"id", "name", "annotations": [message, ...]}, its check run's annotations; RUNS
#          holds the release workflow's runs for this commit, one per line, {"id", "event",
#          "triggering_actor", "created_at"}; RUN_ID is this run. When every such job's annotations say
#          GitHub never acquired a hosted runner, the lineage is retried up to 3 times, each after a longer
#          wait: RETRY=<jobs> then WAIT=<600|1800|5400> (seconds), or past the cap SKIP=capacity-cap: ...,
#          naming the annotation. The lineage is this commit's last run started by anyone but
#          github-actions[bot], up to RUN_ID, and the bot's dispatches since. Any other loss, and any of
#          these files it cannot read (said on stderr), keeps the single retry above, never more.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A gate job no runner took is retried once"
set -eu
ANN=""; RUNS=""; RUN_ID=""
if [ "${1:-}" = --capacity ]; then
  [ "$#" -eq 8 ] || { echo "usage: runner-retry-decision.sh [--capacity ANNOTATIONS RUNS RUN_ID] JOBS GITHUB_REF EVENT TRIGGERING_ACTOR" >&2; exit 1; }
  ANN="$2"; RUNS="$3"; RUN_ID="$4"; shift 4
fi
[ "$#" -eq 4 ] || { echo "usage: runner-retry-decision.sh JOBS GITHUB_REF EVENT TRIGGERING_ACTOR" >&2; exit 1; }
JOBS="$1"; REF="$2"; EVENT="$3"; ACTOR="$4"
[ -r "$JOBS" ] || { echo "runner-retry-decision: cannot read $JOBS" >&2; exit 1; }
[ "$REF" = refs/heads/main ] || { echo "SKIP=not-main"; exit 0; }
if [ -z "$ANN" ] && [ "$EVENT" = workflow_dispatch ] && [ "$ACTOR" = 'github-actions[bot]' ]; then echo "SKIP=already-retried"; exit 0; fi
python3 -I - "$JOBS" "$EVENT" "$ACTOR" "$ANN" "$RUNS" "$RUN_ID" <<'PY'
import json, sys
jobs, event, actor, ann, runs, run_id = sys.argv[1:7]
BOT = "github-actions[bot]"
NOT_ACQUIRED = "was not acquired by Runner of type hosted even after multiple attempts"
WAITS = [600, 1800, 5400]
retried = event == "workflow_dispatch" and actor == BOT

def single():
    print("SKIP=already-retried" if retried else "RETRY=" + ", ".join(n for _, n in lost))
    sys.exit(0)

lost = []
try:
    for line in open(jobs):
        if not line.strip(): continue
        j = json.loads(line)
        if j.get("conclusion") == "cancelled" and not j.get("steps"):
            lost.append((str(j.get("id")), j.get("name") or "?"))
except (OSError, ValueError) as e:
    sys.stderr.write("runner-retry-decision: %s\n" % e)
    if retried: single()
    sys.exit(1)
if not lost:
    print("SKIP=already-retried" if retried else "SKIP=no-runner-loss"); sys.exit(0)
if not ann: single()

def rows(path, what):
    try:
        out = [json.loads(l) for l in open(path) if l.strip()]
        if all(isinstance(r, dict) for r in out): return out
        e = "not one object per line"
    except (OSError, ValueError) as x:
        e = x
    sys.stderr.write("runner-retry-decision: cannot read the %s (%s), so the single retry\n" % (what, e)); single()

by_id = {}
for a in rows(ann, "annotations"):
    if isinstance(a.get("annotations"), list): by_id[str(a.get("id"))] = a["annotations"]
for jid, name in lost:
    if jid not in by_id:
        sys.stderr.write("runner-retry-decision: cannot read the annotations of %s, so the single retry\n" % name); single()
    if not any(NOT_ACQUIRED in str(m) for m in by_id[jid]): single()

rs = rows(runs, "runs")
me = [r for r in rs if str(r.get("id")) == run_id]
if len(me) != 1 or not all(isinstance(r.get("created_at"), str) for r in rs):
    sys.stderr.write("runner-retry-decision: cannot read run %s among the runs, so the single retry\n" % run_id); single()
depth = 0
for r in sorted((r for r in rs if r["created_at"] <= me[0]["created_at"]), key=lambda r: (r["created_at"], str(r.get("id")))):
    depth = depth + 1 if r.get("event") == "workflow_dispatch" and r.get("triggering_actor") == BOT else 0
if depth >= len(WAITS):
    print('SKIP=capacity-cap: %d retries, and GitHub still reports "The job %s"' % (len(WAITS), NOT_ACQUIRED))
else:
    print("RETRY=" + ", ".join(n for _, n in lost))
    print("WAIT=%d" % WAITS[depth])
PY
