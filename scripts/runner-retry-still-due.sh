#!/bin/sh
# platform: host-agnostic
#   usage: runner-retry-still-due.sh HEAD_SHA MAIN_SHA RUNS RUN_ID
#          Whether a runner-loss retry of run RUN_ID at HEAD_SHA may still re-dispatch: RUNS is the release
#          workflow's runs for HEAD_SHA, one JSON object per line with id and status. stdout: GO, else
#          SKIP=main moved to <sha>; its own run publishes, or SKIP=run <id> for <sha> is <status>.
#          Exit 1 on unreadable input.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A gate job no runner took is retried once"
set -eu
[ "$#" -eq 4 ] || { echo "usage: runner-retry-still-due.sh HEAD_SHA MAIN_SHA RUNS RUN_ID" >&2; exit 1; }
HEAD_SHA="$1"; MAIN_SHA="$2"; RUNS="$3"; RUN_ID="$4"
[ -n "$HEAD_SHA" ] && [ -n "$MAIN_SHA" ] && [ -r "$RUNS" ] || { echo "runner-retry-still-due: HEAD_SHA, MAIN_SHA and a readable RUNS are required" >&2; exit 1; }
[ "$MAIN_SHA" = "$HEAD_SHA" ] || { echo "SKIP=main moved to $MAIN_SHA; its own run publishes"; exit 0; }
python3 -I - "$RUNS" "$RUN_ID" "$HEAD_SHA" <<'PY'
import json, sys
runs, me, sha = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    for line in open(runs):
        if not line.strip(): continue
        r = json.loads(line)
        if str(r.get("id")) != me and r.get("status") in ("queued", "in_progress", "waiting", "pending", "requested"):
            print("SKIP=run %s for %s is %s" % (r.get("id"), sha, r.get("status"))); sys.exit(0)
except (OSError, ValueError) as e:
    sys.stderr.write("runner-retry-still-due: %s\n" % e); sys.exit(1)
print("GO")
PY
