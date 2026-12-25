#!/bin/sh
# platform: host-agnostic
# spec: scripts/publish-already-done.sh -- jdk-25 run 49176653583: a reconcile dispatch decided
#       25.0.5.1-mavericks.14 while main's push run for the same commit published it first
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/publish-already-done.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/publish-already-done-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
mkdir "$w/bin"
cat > "$w/bin/git" <<'STUB'
#!/bin/sh
[ "$1" = ls-remote ] || exit 9
[ -f "$W/lsfail" ] && exit 128
cat "$W/refs"
STUB
cat > "$w/bin/gh" <<'STUB'
#!/bin/sh
case "$2" in
  */releases/tags/*) [ -f "$W/release" ] || { echo 'HTTP 404' >&2; exit 1; }; cat "$W/release" ;;
  */actions/runs*) printf '%s\n' "$4" > "$W/jq"; printf '%s\n' https://github.com/Mavergreen/jdk-25/actions/runs/49170362400 ;;
  *) exit 9 ;;
esac
STUB
chmod +x "$w/bin/git" "$w/bin/gh"
S_SHA=bc066886aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
T_SHA=1111111111111111111111111111111111111111
OTHER=2222222222222222222222222222222222222222
V=25.0.5.1-mavericks.14
want() {   # $1 = already=yes|no, $2 = text stderr must contain (or ""), $3 = what it proves
  _rc=0
  W="$w" PATH="$w/bin:$PATH" GITHUB_RUN_ID=49176653583 \
    GITHUB_WORKFLOW_REF="Mavergreen/jdk-25/.github/workflows/release.yml@refs/heads/main" \
    sh "$S" "$V" "$S_SHA" Mavergreen/jdk-25 >"$w/out" 2>"$w/err" || _rc=$?
  [ "$_rc" = 0 ] && [ "$(cat "$w/out")" = "$1" ] || { echo "FAIL: $3: want $1, got exit $_rc"; cat "$w/out" "$w/err"; exit 1; }
  [ -z "$2" ] || grep -qF -- "$2" "$w/err" || { echo "FAIL: $3: stderr lacks '$2'"; cat "$w/err"; exit 1; }
}

: > "$w/refs"
want already=no "" "no tag yet: this run publishes"
printf '%s\trefs/tags/%s\n%s\trefs/tags/%s^{}\n' "$T_SHA" "$V" "$S_SHA" "$V" > "$w/refs"
echo false > "$w/release"
want already=yes "by https://github.com/Mavergreen/jdk-25/actions/runs/49170362400;" "the annotated tag peels to this commit and its release is out"
grep -qF '/actions/runs/49176653583' "$w/err" || { echo "FAIL: the notice must name this run too"; cat "$w/err"; exit 1; }
grep -qF '.id != 49176653583' "$w/jq" && grep -qF '.path == ".github/workflows/release.yml"' "$w/jq" \
  || { echo "FAIL: the other run must be this workflow's, not this run"; cat "$w/jq"; exit 1; }
printf '%s\trefs/tags/%s\n' "$S_SHA" "$V" > "$w/refs"
want already=yes "" "a lightweight tag on this commit"
printf '%s\trefs/tags/%s\n' "$OTHER" "$V" > "$w/refs"
want already=no "" "the tag is on another commit: the publish refuses it as before"
printf '%s\trefs/tags/%s\n' "$S_SHA" "$V" > "$w/refs"
rm "$w/release"
want already=no "" "a tag with no release is not a publish"
echo true > "$w/release"
want already=no "" "a draft is not a publish"
echo false > "$w/release"; : > "$w/lsfail"
want already=no "could not list" "a failed tag lookup leaves the publish's checks to decide"
rm "$w/lsfail"
_rc=0; sh "$S" "$V" >/dev/null 2>&1 || _rc=$?
[ "$_rc" = 2 ] || { echo "FAIL: a missing argument must exit 2, got $_rc"; exit 1; }
python3 - "$here/../.github/workflows/publish-release.yml" <<'PY'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1]))
job = wf["jobs"]["publish"]
steps = job["steps"]
at = [i for i, s in enumerate(steps) if "publish-already-done.sh" in (s.get("run") or "")]
if len(at) != 1:
    print("FAIL: want one step running publish-already-done.sh, got %d" % len(at)); sys.exit(1)
i = at[0]; sid = steps[i].get("id")
if ">> \"$GITHUB_OUTPUT\"" not in steps[i]["run"]:
    print("FAIL: the check does not hand its answer to later steps"); sys.exit(1)
cond = "steps.%s.outputs.already != 'yes'" % sid
for s in steps[i + 1:]:
    c = str(s.get("if", ""))
    if cond in c or "failure" in c:
        continue
    print("FAIL: step %r runs after another run published: if: %r" % (s.get("name") or s.get("uses"), c)); sys.exit(1)
first = [s for s in steps if "publish-own-release.sh" in (s.get("run") or "")][0]
if cond not in str(first.get("if", "")):
    print("FAIL: the first publish does not wait on the check"); sys.exit(1)
out = job["outputs"]
if "steps.%s.outputs.already == 'yes'" % sid not in out["published"]:
    print("FAIL: published must say no when another run published"); sys.exit(1)
if "already-published" not in out or "already-published" not in (wf.get("on") or wf.get(True))["workflow_call"]["outputs"]:
    print("FAIL: callers must see already-published"); sys.exit(1)
PY
echo "PASS: publish-already-done"
