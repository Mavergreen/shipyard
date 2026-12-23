#!/bin/sh
# platform: host-agnostic
#   usage: smoke-reuse-action-test.sh
#          The smoke-reuse action checks only on push and workflow_dispatch runs, records only on
#          pull_request runs, passes every input to its scripts through env, never fails a run on an
#          upload, records the merge commit beside the key and never overwrites a record, passes the smoke
#          job names to the check, and its key step keys the files its globs match, leaving the key empty
#          when none does; its mark step records only a well-formed key and merge commit.
#          Exit 0 clean, 1 on failure.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Smoke a tree once: main reuses its pull request's modern-smoke"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
A="$here/../.github/actions/smoke-reuse/action.yml"
w="$(mktemp -d "${TMPDIR:-/tmp}/smoke-reuse-action.XXXXXX")"; trap 'rm -rf "$w"' EXIT
python3 - "$A" "$w" <<'PY'
import sys, yaml
a = yaml.safe_load(open(sys.argv[1]))
steps = a["runs"]["steps"]
bad = []
ins = a.get("inputs") or {}
if not (ins.get("mode") or {}).get("required"):
    bad.append("input mode must be required")
if str((ins.get("smoke-jobs") or {}).get("default")) != "modern-smoke":
    bad.append("smoke-jobs must default to modern-smoke")
if "files" not in ins or "pkgs" in ins:
    bad.append("the key input is files, not pkgs")
if str((ins.get("retention-days") or {}).get("default")) != "90":
    bad.append("retention-days must default to 90")
for o in ("key", "reuse", "run"):
    if o not in (a.get("outputs") or {}):
        bad.append("output %s must be declared" % o)
for s in steps:
    if "${{" in (s.get("run") or ""):
        bad.append("step %s puts an expression in run:; pass it through env" % s.get("id", s.get("uses", "?")))
by = {s.get("id"): s for s in steps if s.get("id")}
f = by.get("find") or {}
c = f.get("if") or ""
if "github.event_name == 'push'" not in c or "github.event_name == 'workflow_dispatch'" not in c or "pull_request" in c:
    bad.append("find must run on push and workflow_dispatch only: %s" % c)
if "smoke-reuse.sh\" check" not in (f.get("run") or ""):
    bad.append("find must call smoke-reuse.sh check")
if (f.get("env") or {}).get("GH_TOKEN") != "${{ github.token }}":
    bad.append("find must set GH_TOKEN from github.token")
if (f.get("env") or {}).get("SMOKE_JOBS") != "${{ inputs.smoke-jobs }}":
    bad.append("find must pass smoke-jobs as SMOKE_JOBS")
m = by.get("mark") or {}
if (m.get("env") or {}).get("JOB_INDEX") != "${{ strategy.job-index }}":
    bad.append("mark must read strategy.job-index, so only a matrix's leg 0 records")
if "github.event_name == 'pull_request'" not in (m.get("if") or "") or "inputs.mode == 'record'" not in (m.get("if") or ""):
    bad.append("the record must happen only in record mode on a pull_request run")
ups = [s for s in steps if "actions/upload-artifact@v7" in (s.get("uses") or "")]
names = sorted((u.get("with") or {}).get("name") for u in ups)
if names != ["modern-smoke-merge-${{ github.sha }}", "modern-smoke-passed-${{ inputs.key }}"]:
    bad.append("the records are modern-smoke-passed-<key> and modern-smoke-merge-<sha>: %s" % names)
for u in ups:
    if "steps.mark.outputs.ok == 'yes'" not in (u.get("if") or ""):
        bad.append("the upload must follow the mark step")
    if not u.get("continue-on-error"):
        bad.append("the upload must set continue-on-error: true")
    if "overwrite" in (u.get("with") or {}):
        bad.append("a record must never overwrite one: an earlier attempt's or another leg's stands")
open(sys.argv[2] + "/key.sh", "w").write(by["key"]["run"])
open(sys.argv[2] + "/find.sh", "w").write(f.get("run") or "")
open(sys.argv[2] + "/mark.sh", "w").write(m.get("run") or "")
if bad:
    print("FAIL: smoke-reuse action:\n  " + "\n  ".join(bad))
    sys.exit(1)
PY
mkdir -p "$w/scripts" "$w/dist"
printf '#!/bin/sh\necho "$*" > "%s/args"\n[ -z "${KEY_FAIL:-}" ] || exit 1\necho abc\n' "$w" > "$w/scripts/smoke-key.sh"
: > "$w/dist/a 1.pkg"; : > "$w/dist/b.pkg"; : > "$w/dist/c.tar.gz"
run() { GITHUB_OUTPUT="$w/out" SCRIPTS="$w/scripts" FILES="$1" bash "$w/key.sh" > "$w/log" 2>&1; }
: > "$w/out"; (cd "$w" && run 'dist/*.pkg dist/*.tar.gz') || exit 1
grep -qx 'key=abc' "$w/out" || { echo "FAIL: the key step outputs the key: $(cat "$w/out")"; exit 1; }
[ "$(cat "$w/args")" = "dist/a 1.pkg dist/b.pkg dist/c.tar.gz" ] || { echo "FAIL: the key step keys every matched file: $(cat "$w/args")"; exit 1; }
: > "$w/out"; (cd "$w" && run 'none/*.pkg') || exit 1
grep -qx 'key=' "$w/out" && grep -q '::warning::' "$w/log" || { echo "FAIL: no pkg leaves the key empty, warning"; exit 1; }
: > "$w/out"; (cd "$w" && KEY_FAIL=1 run 'dist/b.pkg') || exit 1
grep -qx 'key=' "$w/out" || { echo "FAIL: a failed key is empty: $(cat "$w/out")"; exit 1; }
printf '#!/bin/sh\n[ -z "${RUN_FAIL:-}" ] || exit 1\necho "${RUN_ID_OUT:-}"\n' > "$w/scripts/smoke-reuse.sh"
find_() { GITHUB_OUTPUT="$w/out" GITHUB_STEP_SUMMARY="$w/summary" SCRIPTS="$w/scripts" KEY=abc GITHUB_REPOSITORY=o/r RUN_URL_BASE=u bash "$w/find.sh" > "$w/log" 2>&1; }
: > "$w/out"; RUN_ID_OUT=101 find_
grep -qx 'reuse=yes' "$w/out" && grep -qx 'run=101' "$w/out" || { echo "FAIL: a reusable run outputs reuse=yes and its ID: $(cat "$w/out")"; exit 1; }
for case_ in "RUN_ID_OUT=" "RUN_ID_OUT=junk" "RUN_FAIL=1"; do
  : > "$w/out"; env "$case_" GITHUB_OUTPUT="$w/out" GITHUB_STEP_SUMMARY="$w/summary" SCRIPTS="$w/scripts" KEY=abc GITHUB_REPOSITORY=o/r RUN_URL_BASE=u bash "$w/find.sh" > "$w/log" 2>&1
  grep -qx 'reuse=no' "$w/out" && grep -qx 'run=' "$w/out" || { echo "FAIL: $case_ outputs reuse=no and no run: $(cat "$w/out")"; exit 1; }
done
K=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
H=0123456789abcdef0123456789abcdef01234567
mark() { : > "$w/out"; rm -f "$w/modern-smoke-passed"; GITHUB_OUTPUT="$w/out" RUNNER_TEMP="$w" KEY="$1" GITHUB_SHA="$2" JOB_INDEX="${3-0}" bash "$w/mark.sh" > "$w/log" 2>&1; }
mark "$K" "$H"
grep -qx 'ok=yes' "$w/out" && [ -f "$w/modern-smoke-passed" ] || { echo "FAIL: a well-formed key and merge commit are recorded: $(cat "$w/out" "$w/log")"; exit 1; }
for ji in 1 ''; do
  mark "$K" "$H" "$ji"
  grep -qx 'ok=' "$w/out" && [ ! -f "$w/modern-smoke-passed" ] || { echo "FAIL: matrix leg '$ji' must not record: $(cat "$w/out")"; exit 1; }
done
for c in "|$H" "$K|" "zz|$H" "$K|$H$H" "abc|$H" "$K|${H%?}" "$K|$(echo "$H" | tr a G)"; do
  mark "${c%%|*}" "${c#*|}"
  grep -qx 'ok=' "$w/out" && [ ! -f "$w/modern-smoke-passed" ] && grep -q '::warning::' "$w/log" \
    || { echo "FAIL: mark must refuse key|sha '$c': $(cat "$w/out")"; exit 1; }
done
echo "PASS: smoke-reuse action"
