#!/bin/sh
# platform: host-agnostic
#   usage: smoke-reuse-test.sh
#          smoke-reuse.sh check names a pull request run whose modern-smoke passed on the same key only
#          when it is this repo's pull_request run of this workflow, its head and the merge commit it ran
#          both have the merged commit's tree, and every modern-smoke job of its latest attempt passed
#          with no failed step; anything else, an API error included, names nothing.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/smoke-reuse.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/smoke-reuse.XXXXXX")"; trap 'rm -rf "$work"' EXIT
fail() { echo "FAIL: smoke-reuse: $*"; exit 1; }

# platform: the stub applies the script's own -q filter with jq, as real gh does, to JSON fixtures in
#           $GH_DIR; the fixtures are what vary per case.
mkdir -p "$work/bin" "$work/fx"
cat > "$work/bin/gh" <<'SH'
#!/bin/sh
[ "${GH_FAIL:-}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
echo "$*" >> "$GH_CALLS"
[ "$1" = api ] || { echo "stub gh: unexpected: $*" >&2; exit 3; }
path="$2"; shift 2
[ "$1" = -q ] || { echo "stub gh: expected -q: $*" >&2; exit 3; }
case "$path" in
  repos/o/r/actions/artifacts\?name=modern-smoke-passed-*\&per_page=100) f=artifacts ;;
  repos/o/r/actions/runs/*/artifacts\?per_page=100) f="runart-$(echo "$path" | cut -d/ -f6)" ;;
  repos/o/r/actions/runs/*/jobs\?filter=latest\&per_page=100) f="jobs-$(echo "$path" | cut -d/ -f6)" ;;
  repos/o/r/actions/runs/*) f="run-${path##*/}" ;;
  repos/o/r/git/commits/*) f="commit-${path##*/}" ;;
  repos/o/r) f=repo ;;
  *) echo "stub gh: unexpected: $path" >&2; exit 3 ;;
esac
[ -f "$GH_DIR/$f" ] || { echo "gh: HTTP 404 $path" >&2; exit 1; }
jq -r "$2" "$GH_DIR/$f"
SH
chmod +x "$work/bin/gh"
GH_DIR="$work/fx" GH_CALLS="$work/calls" PATH="$work/bin:$PATH"
GITHUB_WORKFLOW_REF=o/r/.github/workflows/release.yml@refs/heads/main
GITHUB_SHA=mainsha GITHUB_RUN_ID=999
export GH_DIR GH_CALLS PATH GITHUB_WORKFLOW_REF GITHUB_SHA GITHUB_RUN_ID
KEY=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
M=1111111111111111111111111111111111111111

command -v jq > /dev/null 2>&1 || { echo "skip: smoke-reuse: needs jq (CI has it)"; exit 0; }

okjob='{"name": "modern-smoke", "conclusion": "success", "steps": [{"conclusion": "success"}, {"conclusion": "skipped"}]}'
# platform: setup RUN HEAD REPO_ID EVENT EXPIRED HEAD_TREE [PATH] writes one hit and what the API says of
#           it: a merge record for $M, whose tree is T and whose parents are base and HEAD, and one
#           passing modern-smoke job
setup() {
  rm -f "$GH_DIR"/*; TOTAL=
  echo '{"id": 7}' > "$GH_DIR/repo"
  echo '{"tree": {"sha": "T"}}' > "$GH_DIR/commit-mainsha"
  echo "{\"artifacts\": [{\"expired\": $5, \"created_at\": \"2026-12-01T00:00:00Z\", \"workflow_run\": {\"id\": $1, \"head_sha\": \"$2\"}}]}" > "$GH_DIR/artifacts"
  echo "{\"head_repository\": {\"id\": $3}, \"event\": \"$4\", \"path\": \"${7:-.github/workflows/release.yml}\", \"head_sha\": \"$2\"}" > "$GH_DIR/run-$1"
  echo "{\"tree\": {\"sha\": \"$6\"}}" > "$GH_DIR/commit-$2"
  echo "{\"artifacts\": [{\"name\": \"modern-smoke-passed-$KEY\"}, {\"name\": \"modern-smoke-merge-$M\"}]}" > "$GH_DIR/runart-$1"
  echo "{\"tree\": {\"sha\": \"T\"}, \"parents\": [{\"sha\": \"base\"}, {\"sha\": \"$2\"}]}" > "$GH_DIR/commit-$M"
  jobs "$1" "$okjob"
}
jobs() {  # spec: $1 = run, the rest = its latest attempt's jobs as JSON objects; $TOTAL overrides the count
  r=$1; shift
  printf '{"total_count": %s, "jobs": [%s]}\n' "${TOTAL:-$#}" "$(IFS=,; echo "$*")" > "$GH_DIR/jobs-$r"
}
none() {  # spec: $2 is the key to check, $KEY by default
  got="$(sh "$S" check o/r "${2-$KEY}" 2>"$work/err")" || fail "$1: must exit 0"
  [ -z "$got" ] || fail "$1: must print nothing, got: $got"
}
reused() {
  got="$(sh "$S" check o/r "$KEY" 2>"$work/err")" || fail "$1: must exit 0"
  [ "$got" = 101 ] || fail "$1: must reuse run 101, got '$got': $(cat "$work/err")"
}

setup 101 prhead 7 pull_request false T
: > "$GH_CALLS"
reused "a same-repo pull_request run whose head and merge have the merged tree, and whose smoke passed"
grep -q "artifacts?name=modern-smoke-passed-$KEY&" "$GH_CALLS" || fail "looks up the artifact by its key: $(cat "$GH_CALLS")"
grep -q "runs/101/jobs?filter=latest&" "$GH_CALLS" || fail "reads the latest attempt's jobs: $(cat "$GH_CALLS")"
echo "ok: the PR run that smoked the merged tree is reused"

setup 101 prhead 7 pull_request false OTHER
none "a PR head whose tree differs (its release.yml, say) is refused"
setup 101 prhead 8 pull_request false T;                          none "a fork"
setup 101 prhead 7 push false T;                                  none "a push run"
setup 101 prhead 7 workflow_dispatch false T;                     none "a dispatch run"
setup 101 prhead 7 pull_request true T;                           none "an expired artifact"
setup 101 prhead 7 pull_request false T .github/workflows/ci.yml; none "another workflow file"
setup 999 prhead 7 pull_request false T;                          none "this run"
setup 101 prhead 7 pull_request false T
echo '{"head_repository": {"id": 7}, "event": "pull_request", "path": ".github/workflows/release.yml", "head_sha": "otherhead"}' > "$GH_DIR/run-101"
none "a run whose head is not the artifact's"
echo "ok: a changed head tree, a fork, another event or workflow, an expired artifact and this run are refused"

setup 101 prhead 7 pull_request false T
echo "{\"tree\": {\"sha\": \"MOVED\"}, \"parents\": [{\"sha\": \"base\"}, {\"sha\": \"prhead\"}]}" > "$GH_DIR/commit-$M"
none "a merge with a base that changed the tree"
grep -q "merge commit $M has another tree" "$work/err" || fail "says why: $(cat "$work/err")"
echo "{\"tree\": {\"sha\": \"T\"}, \"parents\": [{\"sha\": \"base\"}, {\"sha\": \"elsewhere\"}]}" > "$GH_DIR/commit-$M"
none "a merge record whose commit is not the head merged"
echo '{"artifacts": [{"name": "modern-smoke-passed-x"}]}' > "$GH_DIR/runart-101"; none "no merge record"
grep -q "has no one modern-smoke-merge record" "$work/err" || fail "says why: $(cat "$work/err")"
echo "{\"artifacts\": [{\"name\": \"modern-smoke-merge-$M\"}, {\"name\": \"modern-smoke-merge-2222222222222222222222222222222222222222\"}]}" > "$GH_DIR/runart-101"; none "two merge records"
grep -q "has no one modern-smoke-merge record" "$work/err" || fail "says why: $(cat "$work/err")"
echo '{"artifacts": [{"name": "modern-smoke-merge-HEAD"}]}' > "$GH_DIR/runart-101"; echo '{"tree": {"sha": "T"}, "parents": [{"sha": "prhead"}]}' > "$GH_DIR/commit-HEAD"
none "a merge record naming no commit"
grep -q "its merge record names no commit" "$work/err" || fail "says why: $(cat "$work/err")"
echo "ok: the commit the PR run ran must be its head merged, with the merged tree"

ms() { printf '{"name": "%s", "conclusion": %s, "steps": [{"conclusion": "%s"}]}' "$1" "$2" "${3:-success}"; }
setup 101 prhead 7 pull_request false T
jobs 101 "$(ms 'modern-smoke (arm64)' '"success"')" "$(ms 'modern-smoke (x86_64)' '"failure"' failure)"
none "a matrix with one failing leg"
jobs 101 "$(ms 'modern-smoke (arm64)' '"success"')" "$(ms 'modern-smoke (x86_64)' '"success"')" "$(ms build '"success"')"
reused "a matrix whose every leg passed"
jobs 101 "$(ms modern-smoke '"failure"' failure)"; none "a re-run whose latest attempt failed the smoke"
jobs 101 "$(ms modern-smoke null)"; none "a re-run still running"
jobs 101 "$(ms modern-smoke '"success"' failure)"; none "a smoke job that passed past a failed continue-on-error step"
jobs 101 "$(ms modern-smoke '"success"' cancelled)"; none "a cancelled step"
jobs 101 "$(ms build '"success"')"; none "no modern-smoke job"
jobs 101 "$(ms modern-smoke-extra '"success"')"; none "only a job whose name merely starts with modern-smoke"
TOTAL=150; jobs 101 "$okjob"; TOTAL=; none "more jobs than one page"
grep -q "more than the one page" "$work/err" || fail "says why: $(cat "$work/err")"
jobs 101 "$(ms on-apple-silicon '"success"')"
none "a smoke job named otherwise, by default"
got="$(SMOKE_JOBS=on-apple-silicon sh "$S" check o/r "$KEY")"; [ "$got" = 101 ] || fail "SMOKE_JOBS names the smoke jobs, got '$got'"
got="$(SMOKE_JOBS='on-apple-silicon
modern-smoke' sh "$S" check o/r "$KEY")"; [ -z "$got" ] || fail "every SMOKE_JOBS name must have passed, got '$got'"
jobs 101 "$(ms modern-smoke '"success"' failure | sed 's/"steps": \[/"steps": [{"name": "smoke-reuse record", "conclusion": "failure"}, /')"
none "a failed smoke step beside the record's"
jobs 101 '{"name": "modern-smoke", "conclusion": "success", "steps": [{"name": "smoke", "conclusion": "success"}, {"name": "smoke-reuse record", "conclusion": "failure"}]}'
reused "a record step that failed is the record's business, not the smoke's"
jobs 101 '{"name": "modern-smoke", "conclusion": "success", "steps": [{"name": "Run Mavergreen/shipyard/.github/actions/smoke-reuse@v1", "conclusion": "failure"}]}'
reused "the record step under the action's default name"
jobs 101 '{"name": "modern-smoke", "conclusion": "success", "steps": [{"name": "smoke-reuse recorder", "conclusion": "failure"}]}'
none "a step whose name merely starts with the record's"
echo "ok: every modern-smoke job of the latest attempt must have passed, with no failed step"

setup 101 prhead 7 pull_request false T
echo '{"artifacts": [{"expired": false, "created_at": "2026-12-02T00:00:00Z", "workflow_run": {"id": 102, "head_sha": "badhead"}}, {"expired": false, "created_at": "2026-12-01T00:00:00Z", "workflow_run": {"id": 101, "head_sha": "prhead"}}]}' > "$GH_DIR/artifacts"
echo '{"head_repository": {"id": 7}, "event": "pull_request", "path": ".github/workflows/release.yml", "head_sha": "badhead"}' > "$GH_DIR/run-102"
echo '{"tree": {"sha": "EDITED"}}' > "$GH_DIR/commit-badhead"
reused "a newer refused hit falls through to an older good one"
setup 101 prhead 7 pull_request false T
echo "{\"artifacts\": [{\"name\": \"modern-smoke-passed-$KEY\"}, {\"name\": \"modern-smoke-merge-$M\"}, {\"name\": \"modern-smoke-passed-$KEY\"}, {\"name\": \"modern-smoke-merge-$M\"}]}" > "$GH_DIR/runart-101"
echo '{"artifacts": [{"expired": false, "created_at": "2026-12-01T00:00:01Z", "workflow_run": {"id": 101, "head_sha": "prhead"}}, {"expired": false, "created_at": "2026-12-01T00:00:00Z", "workflow_run": {"id": 101, "head_sha": "prhead"}}]}' > "$GH_DIR/artifacts"
: > "$GH_CALLS"
reused "records two legs wrote, of one merge commit"
jobs 101 "$(ms modern-smoke '"failure"' failure)"
: > "$GH_CALLS"
none "a refused run whose records repeat"
[ "$(grep -c 'runs/101/jobs' "$GH_CALLS")" = 1 ] || fail "a run with repeated records is judged once: $(cat "$GH_CALLS")"
echo "ok: each hit is judged on its own"

setup 101 prhead 7 pull_request false T
got="$(GH_FAIL=1 sh "$S" check o/r "$KEY" 2>"$work/err")" || fail "an API error exits 0"
[ -z "$got" ] || fail "an API error prints nothing: $got"
grep -q '::warning::' "$work/err" || fail "an API error warns: $(cat "$work/err")"
rm "$GH_DIR/commit-prhead"; none "an unreadable PR head"
setup 101 prhead 7 pull_request false T; rm "$GH_DIR/jobs-101"; none "an unreadable jobs list"
setup 101 prhead 7 pull_request false T; rm "$GH_DIR/commit-$M"; none "an unreadable merge commit"
setup 101 prhead 7 pull_request false T
: > "$GH_CALLS"
for bad in "" short "$KEY$KEY" "$(echo "$KEY" | tr a G)"; do none "key '$bad'" "$bad"; done
got="$(GITHUB_SHA= sh "$S" check o/r "$KEY")"; [ -z "$got" ] || fail "no GITHUB_SHA prints nothing"
got="$(GITHUB_WORKFLOW_REF=garbage sh "$S" check o/r "$KEY")"; [ -z "$got" ] || fail "no workflow path prints nothing"
got="$(SMOKE_JOBS=' ' sh "$S" check o/r "$KEY")"; [ -z "$got" ] || fail "no smoke job name prints nothing"
[ ! -s "$GH_CALLS" ] || fail "a bad key, SHA, workflow or job list makes no call: $(cat "$GH_CALLS")"
rc=0; sh "$S" > /dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "no arguments is a usage error: $rc"
echo "ok: any doubt prints nothing and exits 0"
