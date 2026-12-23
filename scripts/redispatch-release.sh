#!/bin/sh
# platform: host-agnostic -- CI-only (retry-release.yml): python3 reads the inputs' JSON
#   usage: redispatch-release.sh WORKFLOW
#          env in: GITHUB_REPOSITORY, EVENT (the original run's github.event_name), DISPATCH_INPUTS (its
#                  github.event.inputs as JSON: toJSON(github.event.inputs); empty or null when it had none)
#          Re-dispatches WORKFLOW on main with the inputs the original run was dispatched with, one -f each,
#          sorted by name; a boolean is passed as true or false. A push-triggered original has none.
#          Inputs it cannot read fail it (exit 1) before anything is dispatched: a retry without them
#          decides differently. RETRY_OF (env, optional: the original run's id, set only when WORKFLOW declares
#          a retry_of input) adds retry_of=RETRY_OF to a dispatched original's inputs, replacing any it carried,
#          so release-decision.sh can finish a person's cut under a hold (QUEUE 360); not a run id fails it.
# spec: tests/redispatch-release-test.sh -- QUEUE 343: recaulk 51127646042, a runner-loss retry of a
#       repackage=true dispatch, ran without it, so release-decision.sh held it and nothing published
set -eu
[ "$#" -eq 1 ] || { echo "usage: redispatch-release.sh WORKFLOW" >&2; exit 2; }
: "${GITHUB_REPOSITORY:?redispatch-release: GITHUB_REPOSITORY is unset}"
set -- workflow run "$1" --repo "$GITHUB_REPOSITORY" --ref main
case "${RETRY_OF:-}" in *[!0-9]*) echo "redispatch-release: RETRY_OF '$RETRY_OF' is not a run id" >&2; exit 1 ;; esac
if [ "${EVENT:-}" = workflow_dispatch ]; then
  pairs="$(printf '%s' "${DISPATCH_INPUTS:-}" | RETRY_OF="${RETRY_OF:-}" python3 -c '
import json, os, sys
raw = sys.stdin.read().strip()
d = json.loads(raw) if raw else None
if d is None: d = {}
if not isinstance(d, dict): raise SystemExit("not an object")
if os.environ.get("RETRY_OF"): d["retry_of"] = os.environ["RETRY_OF"]
for k in sorted(d):
    v = d[k]
    if v is None: continue
    v = ("true" if v else "false") if isinstance(v, bool) else str(v)
    if "\n" in k + v: raise SystemExit("input %s holds a newline" % k)
    print(k + "=" + v)
' 2>&1)" || { echo "redispatch-release: cannot read the original run's inputs: $(printf '%s' "$pairs" | tail -n 1)" >&2; exit 1; }
  while IFS= read -r p; do
    [ -z "$p" ] || set -- "$@" -f "$p"
  done <<EOF
$pairs
EOF
fi
gh "$@"
