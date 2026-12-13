#!/bin/sh
# platform: host-agnostic
#   usage: runner-retry-decision.sh JOBS GITHUB_REF EVENT TRIGGERING_ACTOR
#          JOBS is this run attempt's jobs, one JSON object per line (gh api .../attempts/N/jobs --jq
#          '.jobs[]'). stdout: RETRY=<job, job> when a job ended cancelled with no step run (no runner ever
#          took it), else SKIP=<not-main|already-retried|no-runner-loss>. Exit 1 on unreadable input.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A gate job no runner took is retried once"
set -eu
[ "$#" -eq 4 ] || { echo "usage: runner-retry-decision.sh JOBS GITHUB_REF EVENT TRIGGERING_ACTOR" >&2; exit 1; }
JOBS="$1"; REF="$2"; EVENT="$3"; ACTOR="$4"
[ -r "$JOBS" ] || { echo "runner-retry-decision: cannot read $JOBS" >&2; exit 1; }
[ "$REF" = refs/heads/main ] || { echo "SKIP=not-main"; exit 0; }
if [ "$EVENT" = workflow_dispatch ] && [ "$ACTOR" = 'github-actions[bot]' ]; then echo "SKIP=already-retried"; exit 0; fi
python3 -I - "$JOBS" <<'PY'
import json, sys
lost = []
try:
    for line in open(sys.argv[1]):
        if not line.strip(): continue
        j = json.loads(line)
        if j.get("conclusion") == "cancelled" and not j.get("steps"):
            lost.append(j.get("name") or "?")
except (OSError, ValueError) as e:
    sys.stderr.write("runner-retry-decision: %s\n" % e); sys.exit(1)
print("RETRY=" + ", ".join(lost) if lost else "SKIP=no-runner-loss")
PY
