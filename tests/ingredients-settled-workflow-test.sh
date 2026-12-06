#!/bin/sh
# platform: host-agnostic
set -eu
root="$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)"
workflow="$root/.github/workflows/ingredients-settled.yml"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/ingredients-settled-workflow.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
# spec: scripts/policy/workflow/model.sh -- read the source-bound native model before exercising the actual workflow scripts.
sh "$root/scripts/policy/workflow/model.sh" read "$workflow" --out "$scratch/workflow.tsv"
sh "$root/scripts/policy/structured/bind-source.sh" "$scratch/workflow.tsv" "$workflow" yaml

python3 - "$scratch/workflow.tsv" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from urllib.parse import unquote


def fail(m):
    print("FAIL: " + m); sys.exit(1)

containers = {}
scalars = {}
with open(sys.argv[1], encoding="utf-8") as model:
    for line in model:
        record = line.rstrip("\n").split("\t")
        if record[0] in ("map", "list"):
            containers[record[1]] = record[0]
        elif record[0] == "scalar":
            _, path, kind, value, _line = record
            scalars[path] = (kind, unquote(value, errors="strict"))


def direct_children(parent, paths):
    prefix = parent + "/"
    return [path for path in paths if path.startswith(prefix) and "/" not in path[len(prefix):]]


def fields(parent):
    values = {}
    for path in direct_children(parent, scalars):
        kind, value = scalars[path]
        if kind == "number":
            value = json.loads(value)
        elif kind == "boolean":
            value = value == "true"
        values[path.rsplit("/", 1)[-1]] = value
    return values


mode = fields("$/on/workflow_call/inputs/mode")
if mode.get("required") is not True: fail("mode must be required")

jobs = direct_children("$/jobs", {**containers, **scalars})
if len(jobs) != 1: fail("expected exactly one job")
job_path = jobs[0]
if containers.get(job_path) != "map": fail("job must be a map")
job = fields(job_path)
job["env"] = fields(job_path + "/env")
permissions = job_path + "/permissions"
perms = fields(permissions if permissions in containers or permissions in scalars else "$/permissions")
if perms != {"contents": "read", "statuses": "write", "pull-requests": "read"}:
    fail("wrong permissions: %r" % perms)
if job["runs-on"] != "ubuntu-latest": fail("Linux runners only")

cond = job.get("if") or ""
if "github.event.pull_request.head.repo.full_name == github.repository" not in cond:
    fail("a fork pull request must skip: %r" % cond)
if "inputs.mode == 'sweep'" not in cond: fail("the sweep must not be skipped by the fork test")

steps_path = job_path + "/steps"
if containers.get(steps_path) != "list": fail("steps must be a list")
step_paths = direct_children(steps_path, {**containers, **scalars})
if not step_paths or any(containers.get(path) != "map" for path in step_paths):
    fail("each step must be a map")
steps = [
    {**fields(path), "with": fields(path + "/with"), "env": fields(path + "/env")}
    for path in sorted(step_paths, key=lambda path: int(path.rsplit("/", 1)[-1]))
]
co = [s for s in steps if str(s.get("uses", "")).startswith("actions/checkout")]
if len(co) != 1 or co[0].get("with", {}).get("fetch-depth") != 0:
    fail("checkout must use fetch-depth: 0")
if not any("actions/install@" in str(s.get("uses", "")) for s in steps): fail("shipyard is not installed")

pr = [s for s in steps if s.get("if") == "inputs.mode == 'pr'"]
sw = [s for s in steps if s.get("if") == "inputs.mode == 'sweep'"]
if len(pr) != 1 or len(sw) != 1: fail("need one pr step and one sweep step")
if pr[0].get("env", {}).get("LABELS_JSON") != "${{ toJSON(github.event.pull_request.labels.*.name) }}":
    fail("PR labels must cross the GitHub boundary as exact JSON names")
for step in pr + sw:
    if 'select(.=="urgent" or .=="security")' not in step["run"]:
        fail("status bypass must use exact label names in both modes")
if 'type=="array" and length < 200' not in sw[0]["run"]:
    fail("the sweep must refuse an inventory clipped at its limit")
if "headRefOid" not in sw[0]["run"] or "baseRefOid" not in sw[0]["run"] or "labels" not in sw[0]["run"]:
    fail("sweep must read each PR's own head, base and labels")
if "renovate/" not in sw[0]["run"]: fail("sweep must select renovate/* branches")
if "isCrossRepository" not in sw[0]["run"]: fail("sweep must tell fork PRs from same-repo ones")
if "not a Renovate PR; not checked" not in sw[0]["run"]: fail("sweep must post success, described as not checked, on every non-Renovate PR, forks included")
if sw[0]["run"].count("statuses/") != 2 or "others.tsv" not in sw[0]["run"]: fail("sweep must post for the non-Renovate PRs in a loop of its own")

for s in pr + sw:
    r = s["run"]
    if "ingredients-settled.sh" not in r: fail("step does not run ingredients-settled.sh")
    if "context=ingredients-settled" not in r: fail("status context must be ingredients-settled")
    if "statuses/" not in r: fail("step does not post a commit status")
    for st in ("success", "pending", "failure"):
        if "state=" + st not in r: fail("missing state " + st)
    if "0) state=success" not in r or "1) state=pending" not in r or "*) state=failure" not in r:
        fail("exit codes must map 0 success, 1 pending, anything else failure")
    if "[:140]" not in r: fail("description must be trimmed to 140 characters")
    if "GH_TOKEN" not in str(s.get("env", {})): fail("step needs GH_TOKEN")

last = steps[-1]
if last.get("if") != "failure() && inputs.mode == 'pr'": fail("last step must post failure when the job fails in pr mode: %r" % last.get("if"))
if "state=failure" not in last["run"] or "context=ingredients-settled" not in last["run"]: fail("failure step must post failure to ingredients-settled")
if "github.event.pull_request.head.sha" not in str(last.get("env", {})) or "GH_TOKEN" not in str(last.get("env", {})): fail("failure step needs head sha and GH_TOKEN in env")
if "SHIPYARD" in str(last): fail("failure step must not depend on the install step")
if "</dev/null" not in sw[0]["run"]: fail("sweep loop commands must read /dev/null")

for s in steps:
    r = s.get("run") or ""
    if "gh run rerun" in r or "gh workflow run" in r: fail("no re-runs or dispatches")
    if "${{" in r: fail("an expression is interpolated into a run: script")

with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    fake_gh = root / "gh"
    fake_gh.write_text("""#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
if args[:2] == ["pr", "list"]:
    assert args[2:8] == ["--repo", "Mavergreen/example", "--state", "open", "--limit", "200"]
    if os.environ["SWEEP_READ_FAIL"]:
        sys.exit(1)
    print(os.environ["SWEEP_PRS"])
elif args[0] == "api" and args[1].startswith("repos/Mavergreen/example/statuses/"):
    assert len(args) == 8 and args[2::2] == ["-f"] * 3
    fields = dict(field.split("=", 1) for field in args[3::2])
    assert set(fields) == {"state", "context", "description"}
    assert len(fields["description"]) <= 140
    with open(os.environ["STATUS_LOG"], "a") as log:
        print(json.dumps([args[1], fields]), file=log)
else:
    sys.exit(90)
""")
    fake_gh.chmod(0o755)
    settled = root / "ingredients-settled.sh"
    settled.write_text('printf "%s\\n" "$FIXTURE_OUTPUT"\nexit "$FIXTURE_RESULT"\n')
    status_log = root / "status.jsonl"
    head = "a" * 40
    fork_head = "b" * 40
    base = "c" * 40
    env = {
        **os.environ, **job.get("env", {}),
        "PATH": f"{root}:{os.environ['PATH']}", "GH_TOKEN": "", "GITHUB_TOKEN": "",
        "SHIPYARD_SCRIPTS": str(root), "STATUS_LOG": str(status_log),
        "SWEEP_READ_FAIL": "",
        "REPO": "Mavergreen/example", "BASE": base, "HEAD": head,
        "BRANCH": "renovate/ingredient", "LABELS_JSON": "[]",
        "SWEEP_PRS": json.dumps([
            {"number": 1, "headRefName": "renovate/ingredient", "headRefOid": head,
             "baseRefOid": base, "isCrossRepository": False, "labels": []},
            {"number": 2, "headRefName": "renovate/fork", "headRefOid": fork_head,
             "baseRefOid": base, "isCrossRepository": True, "labels": []},
        ]),
    }
    wait = "WAITING at most 23h09m more (24h after ingredient 1.2.3 was published)"
    lag = "lagging for ingredient 1.2.3"
    long_lag = lag + " " + "é" * 160
    for label, step in (("pr", pr[0]), ("sweep", sw[0])):
        for code, output, state, description in (
            (1, f"::notice::ignore\nWAITING {lag}\n{wait}", "pending", f"WAITING up to 23h09m: {lag}"),
            (1, f"WAITING {long_lag}\n{wait}", "pending", f"WAITING up to 23h09m: {long_lag}"[:140]),
            (1, f"WAITING {lag}\n{wait.replace('23h09m', '23h69m')}", "pending", f"WAITING {lag}"),
            (1, f"WAITING {lag}\n{wait}\nadditional output", "pending", f"WAITING {lag}"),
            (1, wait, "pending", wait),
            (0, f"::notice::ignore\nSETTLED labelled urgent\n{wait}", "success", "SETTLED labelled urgent"),
            (2, f"FAILED upstream unavailable\n{wait}", "failure", "FAILED upstream unavailable"),
        ):
            status_log.write_text("")
            subprocess.run(["bash", "-ec", step["run"]], cwd=root,
                           env={**env, "FIXTURE_OUTPUT": output, "FIXTURE_RESULT": str(code)},
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
            got = [json.loads(line) for line in status_log.read_text().splitlines()]
            expected = [[f"repos/Mavergreen/example/statuses/{head}",
                         {"state": state, "context": "ingredients-settled", "description": description}]]
            if label == "sweep":
                expected.append([f"repos/Mavergreen/example/statuses/{fork_head}",
                                 {"state": "success", "context": "ingredients-settled",
                                  "description": "not a Renovate PR; not checked"}])
            if got != expected:
                fail(f"{label} status payload differs: {got!r} != {expected!r}")

    sample = json.loads(env["SWEEP_PRS"])[0]
    clipped = json.dumps([dict(sample, number=i, headRefOid=f"{i:040x}") for i in range(1, 201)])
    unknown_repo = dict(sample, number=2, headRefOid="d" * 40)
    missing_repo = {key: value for key, value in unknown_repo.items() if key != "isCrossRepository"}
    fork_sample = json.loads(env["SWEEP_PRS"])[1]
    missing_fork_head = {key: value for key, value in fork_sample.items() if key != "headRefOid"}
    selected = dict(sample, number=3, headRefOid="e" * 40)
    missing_number = {key: value for key, value in selected.items() if key != "number"}
    missing_base = {key: value for key, value in selected.items() if key != "baseRefOid"}
    bad_inventories = []
    for label, override in (
        ("multiple valid documents", {"SWEEP_PRS": json.dumps([sample]) + "\n" + json.dumps([fork_sample])}),
        ("missing same-repo number", {"SWEEP_PRS": json.dumps([sample, missing_number])}),
        ("invalid same-repo branch", {"SWEEP_PRS": json.dumps([sample, dict(selected, headRefName="")])}),
        ("missing selected base", {"SWEEP_PRS": json.dumps([sample, missing_base])}),
        ("missing selected label identity", {"SWEEP_PRS": json.dumps([sample, dict(selected, labels=[{}])])}),
        ("missing fork head", {"SWEEP_PRS": json.dumps([sample, missing_fork_head])}),
        ("null same-repo head", {"SWEEP_PRS": json.dumps([fork_sample, dict(sample, headRefOid=None)])}),
        ("malformed fork head", {"SWEEP_PRS": json.dumps([sample, dict(fork_sample, headRefOid=fork_head + "\n")])}),
        ("missing repository class", {"SWEEP_PRS": json.dumps([sample, missing_repo])}),
        ("null repository class", {"SWEEP_PRS": json.dumps([sample, dict(unknown_repo, isCrossRepository=None)])}),
        ("string repository class", {"SWEEP_PRS": json.dumps([sample, dict(unknown_repo, isCrossRepository="true")])}),
        ("failed list read", {"SWEEP_READ_FAIL": "1"}),
        ("malformed list", {"SWEEP_PRS": '{"message":"invalid"}'}),
        ("clipped list", {"SWEEP_PRS": clipped}),
    ):
        status_log.write_text("")
        result = subprocess.run(["bash", "-ec", sw[0]["run"]], cwd=root, env={**env, **override},
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if result.returncode == 0 or status_log.read_text():
            bad_inventories.append(label)
    if bad_inventories:
        fail("sweep did not stop before posting statuses for " + ", ".join(bad_inventories))

    status_log.write_text("")
    subprocess.run(["bash", "-ec", sw[0]["run"]], cwd=root, env={**env, "SWEEP_PRS": "[]"}, check=True)
    if status_log.read_text():
        fail("an empty inventory produced statuses")

    status_log.write_text("")
    subprocess.run(["bash", "-ec", last["run"]], cwd=root, env=env, check=True)
    got = [json.loads(line) for line in status_log.read_text().splitlines()]
    if got != [[f"repos/Mavergreen/example/statuses/{head}",
                {"state": "failure", "context": "ingredients-settled",
                 "description": "ingredients-settled could not run; see the workflow log"}]]:
        fail(f"PR job failure status differs: {got!r}")

print("ok: ingredients-settled posts the status in both modes and skips fork PRs in pr mode and the sweep marks them not checked")
PY
echo "PASS: ingredients-settled-workflow"
