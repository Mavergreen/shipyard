#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Renovate carries reviewed Objective-C evidence"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/objc-refresh-action.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: objc-refresh-action: $*"; bad=1; }
python3 - "$root" "$w/step" <<'PY' || exit 1
import sys, yaml
root, out = sys.argv[1], sys.argv[2]
a = yaml.safe_load(open(root + "/.github/actions/objc-refresh/action.yml"))
st = a["runs"]["steps"]; bad = []
r = [s for s in st if s.get("id") == "refresh"]
up = [s for s in st if str(s.get("uses", "")).startswith("actions/upload-artifact@")]
if len(r) != 1 or len(up) != 1: bad.append("want one refresh step and one upload step")
else:
    if "${{" in r[0]["run"]: bad.append("the refresh step interpolates an expression into run:")
    if up[0].get("if") != "steps.refresh.outputs.offer == 'yes'": bad.append("upload only what the refresh offered")
    if up[0]["with"].get("name") != "objc-refresh-${{ inputs.name }}": bad.append("artifact name must be objc-refresh-<name>")
    open(out, "w").write(r[0]["run"])
w = yaml.safe_load(open(root + "/.github/workflows/objc-refresh-commit.yml"))
j = w["jobs"]["commit"]
if j.get("permissions") != {"contents": "read", "actions": "read"}: bad.append("the commit job's own token only reads")
if "renovate/" not in j.get("if", "") or "head.repo.full_name == github.repository" not in j.get("if", ""):
    bad.append("the commit job runs only on this repository's Renovate branches")
run = "\n".join(s.get("run", "") for s in j["steps"])
for need in ("objc-refresh-accept.sh", '[ "$head" = "$RAN_ON" ]', "mavergreen-pins-bot[bot]"):
    if need not in run: bad.append("the commit step lacks " + need)
if run.index('[ "$head" = "$RAN_ON" ]') > run.index("git push"): bad.append("the head check must precede the push")
if bad: print("FAIL: objc-refresh-action:\n  " + "\n  ".join(bad)); sys.exit(1)
PY

mkdir -p "$w/dd/bin"
cat > "$w/dd/bin/drydock-objc" <<'S'
#!/bin/sh
[ "$1" = refresh ] && [ $# -gt 1 ] || exit 2
shift; while [ $# -gt 0 ]; do case "$1" in --reviewed) rv="$2" ;; --output) o="$2" ;; --report) rp="$2" ;; esac; shift 2; done
sed 's/arb-3.6.1/arb-3.7.0/' "$rv" > "$o"
printf '{"findings":[],"kind":"objc-refresh-report","repinned":[{"from":"3.6.1","name":"arb","to":"3.7.0"}],"result":"carried","schema":1}\n' > "$rp"
S
chmod +x "$w/dd/bin/drydock-objc"
E=objc/x86_64-apple-darwin/codex-reviewed-evidence.json
mkdir -p "$w/up/objc/x86_64-apple-darwin"; git -C "$w/up" init -q -b main
printf '{"schema":2,"cite":"crate:arb-3.6.1/x"}\n' > "$w/up/$E"; printf '[[package]]\nname = "arb"\nversion = "3.7.0"\n' > "$w/up/Cargo.lock"
git -C "$w/up" add -A; git -C "$w/up" -c user.name=x -c user.email=x@y commit -q -m base
git clone -q "$w/up" "$w/repo"; git -C "$w/repo" checkout -q -b renovate/x
: > "$w/artifact"; mkdir -p "$w/crates"
step() {   # $1 = branch, $2 = the evidence command
  rm -rf "$w/rt"; mkdir -p "$w/rt"; : > "$w/rt/out"
  (cd "$w/repo" && env MAVERGREEN_DRYDOCK_PREFIX="$w/dd" GITHUB_ACTION_PATH="$root/.github/actions/objc-refresh" \
    RUNNER_TEMP="$w/rt" GITHUB_OUTPUT="$w/rt/out" GITHUB_STEP_SUMMARY="$w/rt/sum" HEAD_REF="$1" FROM_HERE=true \
    PAIRS="$E=$w/artifact" LOCK=Cargo.lock CRATES="$w/crates" SRC= SDK= EVIDENCE="$2" bash "$w/step") > "$w/log" 2>&1
}
step main true || fail "not renovate: the step failed"
[ ! -s "$w/rt/out" ] || fail "not renovate: offered something"
grep -q 'not a Renovate branch' "$w/log" || fail "not renovate: does not say so"
step renovate/x "grep -q arb-3.7.0 $E" || fail "carried: the step failed: $(cat "$w/log")"
grep -qx offer=yes "$w/rt/out" || fail "carried: nothing offered: $(cat "$w/log")"
grep -q 'arb-3.7.0' "$w/rt/objc-refresh/$E" || fail "carried: the offered file is not the refreshed one"
grep -q 'arb-3.6.1' "$w/repo/$E" || fail "carried: the tree's reviewed file must be restored after the evidence run"
step renovate/x false || fail "evidence fails: the step must not fail the job"
[ ! -s "$w/rt/out" ] || fail "evidence fails: offered something"
grep -q '::error::the carried evidence fails' "$w/log" || fail "evidence fails: no error line"
grep -q 'arb-3.6.1' "$w/repo/$E" || fail "evidence fails: the tree's reviewed file must be restored"
[ "$bad" -eq 0 ] || exit 1
echo "PASS: objc-refresh-action"
