#!/bin/sh
# platform: host-agnostic
#   usage: workflow-declares-input.sh WORKFLOW_FILE INPUT
#          Whether the workflow file declares INPUT under on.workflow_dispatch.inputs, so that a dispatch may
#          pass it. Exit 0 it does, 1 it does not, 2 usage, an unreadable file, or no PyYAML to read it with
#          (the runner does not promise it; never read as "not declared").
# spec: tests/retry-decision.bats "declared" -- a dispatch with an input the workflow lacks is a 422
set -eu
[ "$#" -eq 2 ] && [ -r "$1" ] || { echo "usage: workflow-declares-input.sh WORKFLOW_FILE INPUT" >&2; exit 2; }
f="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
# platform: PyYAML is often a user-site install, which python3 -I hides; run from / so the checkout is not on sys.path
cd /
python3 - "$f" "$2" <<'PY'
import sys
try:
    import yaml
except ImportError as e:
    sys.stderr.write("workflow-declares-input: cannot read %s: PyYAML is not installed (%s)\n" % (sys.argv[1], e)); sys.exit(2)
try:
    w = yaml.safe_load(open(sys.argv[1]))
except Exception as e:
    sys.stderr.write("workflow-declares-input: %s\n" % e); sys.exit(2)
on = (w or {}).get("on", (w or {}).get(True)) or {}
d = on.get("workflow_dispatch") if isinstance(on, dict) else None
ins = (d or {}).get("inputs") or {} if isinstance(d, dict) else {}
sys.exit(0 if sys.argv[2] in ins else 1)
PY
