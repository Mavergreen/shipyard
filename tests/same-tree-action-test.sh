#!/bin/sh
# platform: host-agnostic
#   usage: same-tree-action-test.sh
#          The same-tree action declares its inputs and the reuse output, looks for a green run only
#          when publish is exactly false or no, uploads the stamp only when nothing is reused, and passes
#          every input to its scripts through env. Exit 0 clean, 1 on failure.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Skip a build of a tree that is already green"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
python3 - "$here/../.github/actions/same-tree/action.yml" <<'PY'
import sys, yaml
a = yaml.safe_load(open(sys.argv[1]))
steps = a["runs"]["steps"]
bad = []
ins = a.get("inputs") or {}
for n in ("publish", "require-jobs"):
    if not (ins.get(n) or {}).get("required"):
        bad.append("input %s must be declared and required" % n)
if str((ins.get("retention-days") or {}).get("default")) != "30":
    bad.append("input retention-days must default to 30")
if "reuse" not in (a.get("outputs") or {}):
    bad.append("output reuse must be declared")
finds = [s for s in steps if "same-tree-green.sh\" find" in (s.get("run") or "")]
if len(finds) != 1:
    bad.append("expected exactly one find call, got %d" % len(finds))
else:
    f = finds[0]
    cond = f.get("if") or ""
    if "inputs.publish == 'false'" not in cond or "inputs.publish == 'no'" not in cond:
        bad.append("find's if must admit inputs.publish == 'false' and == 'no'")
    if "!=" in cond.replace("steps.stamp.outputs.stamp != ''", ""):
        bad.append("find's if must admit only the exact strings 'false' and 'no' (no != test on publish)")
    import re
    if set(re.findall(r"inputs\.publish == '([^']*)'", cond)) != {"false", "no"}:
        bad.append("find's if must compare publish to exactly 'false' and 'no'")
    if (f.get("env") or {}).get("GH_TOKEN") != "${{ github.token }}":
        bad.append("find must set GH_TOKEN from github.token")
    if "REQUIRE_JOBS" not in (f.get("env") or {}):
        bad.append("require-jobs must reach find through env")
ups = [s for s in steps if "actions/upload-artifact@v7" in (s.get("uses") or "")]
if len(ups) != 1:
    bad.append("expected exactly one upload-artifact@v7 step, got %d" % len(ups))
else:
    u = ups[0]
    if "outputs.reuse == ''" not in (u.get("if") or ""):
        bad.append("the upload must happen only when reuse is empty")
    if str((u.get("with") or {}).get("if-no-files-found")) != "error":
        bad.append("the upload must set if-no-files-found: error")
    if not u.get("continue-on-error"):
        bad.append("the upload must set continue-on-error: true")
    if (u.get("with") or {}).get("overwrite") is not True:
        bad.append("the upload must set overwrite: true")
stamps = [s for s in steps if s.get("id") == "stamp"]
if len(stamps) != 1:
    bad.append("expected exactly one stamp step")
else:
    r = stamps[0].get("run") or ""
    if '2>/dev/null)" || stamp=""' not in r:
        bad.append("the stamp step must tolerate a failing script")
    if "${SHIPYARD_SCRIPTS:-}" not in r:
        bad.append("the stamp step must guard an unset SHIPYARD_SCRIPTS")
    if "::warning::" not in r:
        bad.append("the stamp step must warn when it has no stamp")
if finds:
    r = finds[0].get("run") or ""
    if '|| reuse=""' not in r:
        bad.append("the find step must tolerate a failing script")
    if "${SHIPYARD_SCRIPTS:-}" not in r:
        bad.append("the find step must guard an unset SHIPYARD_SCRIPTS")
for s in steps:
    if "${{ inputs." in (s.get("run") or ""):
        bad.append("inputs must reach run steps through env, not the script text")
if bad:
    print("FAIL: same-tree-action:\n  " + "\n  ".join(bad)); sys.exit(1)
print("PASS: same-tree-action")
PY
