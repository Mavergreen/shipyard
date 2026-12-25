#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$here/../.github/workflows/retry-release.yml"

python3 - "$w" <<'PY'
import sys, yaml
raw = open(sys.argv[1]).read()
wf = yaml.safe_load(raw)
def fail(m):
    print("FAIL: " + m); sys.exit(1)

on = wf.get("on", wf.get(True))
inputs = on["workflow_call"]["inputs"]
v = inputs.get("version") or fail("no version input")
if not v.get("required"): fail("version must be required")
r = inputs.get("release-workflow") or fail("no release-workflow input")
if r.get("default") != "release.yml": fail("release-workflow must default to release.yml")
if r.get("required"): fail("release-workflow must be optional")

job = list(wf["jobs"].values())
if len(job) != 1: fail("expected exactly one job")
job = job[0]
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A gate job no runner took is retried once" -- these
#       two read check-run annotations, the caller's own and another repo's: HTTP 200 (shipyard run 51768845955)
perms = job.get("permissions", wf.get("permissions"))
if perms != {"contents": "read", "actions": "write"}:
    fail("permissions must be contents: read, actions: write, got %r" % perms)

steps = job["steps"]
dec = [s for s in steps if s.get("id") == "decide"]
if not dec: fail("no decide step")
if "retry-decision.sh" not in dec[0].get("run", ""): fail("decide step does not run retry-decision.sh")
if "github.event.inputs.reconcile" not in str(dec[0].get("env", {})): fail("decide step is not given github.event.inputs.reconcile")

disp = [s for s in steps if "gh workflow run" in (s.get("run") or "") and "steps.decide." in (s.get("if") or "")]
if len(disp) != 1: fail("expected exactly one tag-race dispatch step")
d = disp[0]
cond = d.get("if") or ""
if "steps.decide.outputs.answer" not in cond or "'RETRY'" not in cond:
    fail("dispatch must be conditioned on the decision output being RETRY: %r" % cond)
if "-f reconcile=true" not in d["run"]: fail("dispatch must pass -f reconcile=true")
if "--repo" not in d["run"] and "GH_REPO" not in str(d.get("env", {})):
    fail("dispatch must name the repo (--repo or GH_REPO): the job has no checkout")
if "--ref main" not in d["run"]: fail("dispatch must use --ref main")
if "::notice::" not in d["run"]: fail("dispatch must say which version it lost")
if steps.index(d) < steps.index(dec[0]): fail("dispatch runs before the decision")
if "--head \"$HEAD_SHA\"" not in dec[0]["run"] or dec[0].get("env", {}).get("HEAD_SHA") != "${{ github.sha }}":
    fail("the decision must be given this run's own commit (--head), so a tag on it is not a race")
if "SKIP=own-release" not in dec[0]["run"] or "::notice::" not in dec[0]["run"]: fail("an own-release answer must say so as a notice")
r = d["run"]
if not (0 <= r.find("workflow-declares-input.sh") < r.find("gh workflow run")): fail("the dispatch must first check the workflow declares reconcile")
if "::error::" not in r: fail("a workflow without the reconcile input must be an error naming it")
if '[ "$rc" = 2 ]' not in r or r.find('[ "$rc" = 2 ]') > r.find("declares no workflow_dispatch input"):
    fail("an unreadable workflow (no PyYAML) must be its own error, before the not-declared one")

for s in steps:
    if "${{ inputs." in (s.get("run") or "") or "${{ github.event.inputs." in (s.get("run") or ""):
        fail("an input is interpolated into a run: script")
pr = inputs.get("publish-result") or fail("no publish-result input")
if pr.get("default") != "failure" or pr.get("required"): fail("publish-result must be optional, defaulting to failure, the tag-race path")
if "publishing" not in inputs or inputs["publishing"].get("required"): fail("publishing must be an optional input")
if dec[0].get("if") != "inputs.publish-result == 'failure'": fail("the tag-race decision must run only on a failed publish")
by = {s.get("id"): s for s in steps}
lost = by.get("lost") or fail("no runner-loss decision step (id lost)")
if lost.get("if") != "inputs.publish-result == 'skipped' && inputs.publishing == 'yes'":
    fail("the runner-loss decision must run only on a skipped publish that would have published")
if "runner-retry-decision.sh" not in lost.get("run", ""): fail("lost step does not run runner-retry-decision.sh")
rd = [s for s in steps if "redispatch-release.sh" in (s.get("run") or "") and "steps.lost." in (s.get("if") or "")]
if len(rd) != 1: fail("expected exactly one runner-loss dispatch step, through redispatch-release.sh")
r = rd[0]["run"]
if "gh workflow run" in r: fail("the runner-loss dispatch must go through redispatch-release.sh, which carries the original's inputs")
if not (r.find('sleep "$WAIT"') >= 0 and r.find('sleep "$WAIT"') < r.find("runner-retry-still-due.sh") < r.find("redispatch-release.sh")):
    fail("the runner-loss re-check must come after the wait and before the dispatch")
# spec: scripts/runner-retry-decision.sh "--capacity" -- the wait is the decision's WAIT, 10 minutes when it gives none
if rd[0].get("env", {}).get("WAIT") != "${{ steps.lost.outputs.wait || '600' }}": fail("the wait must be the decision's WAIT, else 600")
lr = lost["run"]
if "--capacity" not in lr: fail("the runner-loss decision must be given --capacity")
if "/check-runs/" not in lr or "/annotations" not in lr: fail("the lost jobs' check-run annotations must be fetched")
if "triggering_actor" not in lr or "created_at" not in lr or "head_sha=" not in lr: fail("this commit's runs, with event, actor and time, must be fetched")
if "set -- --capacity" not in lr or lr.find("capok=no") > lr.find("set -- --capacity"): fail("--capacity must be passed only when every fetch succeeded")
if lr.count("::warning title=no runner::") < 2 or "-s \"$err\"" not in lr: fail("a fallback from the capacity path, a failed fetch or the decision's own, must be a warning, never silent")
if 'wait=' not in lr or 'answer=' not in lr: fail("the lost step must output the answer and the wait separately")
if lost.get("env", {}).get("RELEASE_WORKFLOW") != "${{ inputs.release-workflow }}": fail("the lost step must know the release workflow, to list its runs")
cap = [s for s in steps if "SKIP=capacity-cap" in (s.get("if") or "")]
if len(cap) != 1 or "::error title=no runner::" not in cap[0].get("run", "") or cap[0].get("env", {}).get("ANSWER") != "${{ steps.lost.outputs.answer }}":
    fail("a capacity cap must be an error naming GitHub's annotation, so a person sees why main is red")
if "-f reconcile" in r: fail("a runner-loss retry is a fresh release run, not a reconcile")
# spec: scripts/redispatch-release.sh -- QUEUE 343: recaulk 51127646042 lost its original's repackage=true
env = rd[0].get("env", {})
if env.get("DISPATCH_INPUTS") != "${{ toJSON(github.event.inputs) }}" or env.get("EVENT") != "${{ github.event_name }}":
    fail("the runner-loss dispatch must be given the original run's event name and its inputs as JSON")
if "::warning title=no runner::" not in r: fail("the runner-loss retry must warn 'no runner'")
# spec: scripts/retry-of-cut.sh -- QUEUE 360: the retry names its original only where the caller declares retry_of
if 'workflow-declares-input.sh' not in r or ' retry_of' not in r: fail("the runner-loss dispatch must ask whether the caller declares retry_of")
if 'RETRY_OF="$RUN_ID"' not in r or r.find('RETRY_OF="$RUN_ID"') > r.find("redispatch-release.sh"):
    fail("the runner-loss dispatch must set RETRY_OF to this run's id before redispatch-release.sh, when retry_of is declared")
print("ok: retry-release dispatches only on RETRY, with reconcile=true; a lost runner re-dispatches after the wait, re-checked")
PY
echo "PASS: retry-release-workflow"
