#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a declared state, not an event" -- only main publishes: publish-release.yml's first step refuses any other
#       caller ref, as the backstop behind release-needed.sh and check-release-version.sh.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$here/../.github/workflows/publish-release.yml"

python3 - "$w" <<'PY'
import copy, os, subprocess, sys, tempfile, yaml

NAME = "Refuse a ref other than main"

def why(wf):
    steps = wf["jobs"]["publish"]["steps"]
    if not steps or steps[0].get("name") != NAME:
        return "the publish job's first step is not '%s'" % NAME
    run = steps[0].get("run") or ""
    def rc(ref):
        with tempfile.NamedTemporaryFile("w", suffix=".sh", delete=False) as f:
            f.write(run)
        env = dict(os.environ, GITHUB_REF=ref)
        r = subprocess.run(["sh", f.name], env=env, capture_output=True).returncode
        os.unlink(f.name)
        return r
    if rc("refs/heads/try-a-thing") == 0:
        return "the step lets refs/heads/try-a-thing publish"
    if rc("refs/tags/1.0") == 0:
        return "the step lets a tag ref publish"
    if rc("refs/heads/main") != 0:
        return "the step refuses refs/heads/main"
    return ""

wf = yaml.safe_load(open(sys.argv[1]))
w = why(wf)
if w:
    print("FAIL: " + w); sys.exit(1)

deleted = copy.deepcopy(wf); del deleted["jobs"]["publish"]["steps"][0]
warns = copy.deepcopy(wf); warns["jobs"]["publish"]["steps"][0]["run"] = 'echo "::warning::not main"'
moved = copy.deepcopy(wf); s = moved["jobs"]["publish"]["steps"]; s.append(s.pop(0))
for label, m in (("a deleted guard", deleted), ("a guard that only warns", warns), ("a guard after the uploads", moved)):
    if not why(m):
        print("FAIL: accepted " + label); sys.exit(1)
    print("  refused %s: %s" % (label, why(m)))
print("PASS: publish-ref-gate")
PY
