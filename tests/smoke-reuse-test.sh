#!/bin/sh
# platform: host-agnostic
#   usage: smoke-reuse-test.sh
#          smoke-reuse.sh check names a pull request run whose modern-smoke passed on the same key only
#          when it is this repo's pull_request run of this workflow and its head's tree is the merged
#          commit's tree; anything else, an API error included, names nothing.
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

command -v jq > /dev/null 2>&1 || { echo "skip: smoke-reuse: needs jq (CI has it)"; exit 0; }

# platform: setup RUN HEAD REPO_ID EVENT EXPIRED HEAD_TREE [PATH] writes one hit and what the API says of it
setup() {
  rm -f "$GH_DIR"/*
  echo '{"id": 7}' > "$GH_DIR/repo"
  echo '{"tree": {"sha": "T"}}' > "$GH_DIR/commit-mainsha"
  echo "{\"artifacts\": [{\"expired\": $5, \"created_at\": \"2026-12-01T00:00:00Z\", \"workflow_run\": {\"id\": $1, \"head_sha\": \"$2\"}}]}" > "$GH_DIR/artifacts"
  echo "{\"head_repository\": {\"id\": $3}, \"event\": \"$4\", \"path\": \"${7:-.github/workflows/release.yml}\", \"head_sha\": \"$2\"}" > "$GH_DIR/run-$1"
  echo "{\"tree\": {\"sha\": \"$6\"}}" > "$GH_DIR/commit-$2"
}
none() {  # spec: $2 is the key to check, $KEY by default
  got="$(sh "$S" check o/r "${2-$KEY}")" || fail "$1: must exit 0"
  [ -z "$got" ] || fail "$1: must print nothing, got: $got"
}

setup 101 prhead 7 pull_request false T
got="$(sh "$S" check o/r "$KEY")"
[ "$got" = 101 ] || fail "a same-repo pull_request run whose head has the merged tree is reused, got: $got"
grep -q "artifacts?name=modern-smoke-passed-$KEY&" "$GH_CALLS" || fail "looks up the artifact by its key: $(cat "$GH_CALLS")"
echo "ok: the PR run that smoked the merged tree is reused"

setup 101 prhead 7 pull_request false OTHER
none "a PR head whose tree differs (its release.yml, say) is refused"
setup 101 prhead 8 pull_request false T;                         none "a fork"
setup 101 prhead 7 push false T;                                 none "a push run"
setup 101 prhead 7 workflow_dispatch false T;                    none "a dispatch run"
setup 101 prhead 7 pull_request true T;                          none "an expired artifact"
setup 101 prhead 7 pull_request false T .github/workflows/ci.yml; none "another workflow file"
setup 999 prhead 7 pull_request false T;                         none "this run"
setup 101 prhead 7 pull_request false T
echo '{"head_repository": {"id": 7}, "event": "pull_request", "path": ".github/workflows/release.yml", "head_sha": "otherhead"}' > "$GH_DIR/run-101"
none "a run whose head is not the artifact's"
echo "ok: a changed tree, a fork, another event or workflow, an expired artifact and this run are refused"

setup 101 prhead 7 pull_request false T
echo '{"artifacts": [{"expired": false, "created_at": "2026-12-02T00:00:00Z", "workflow_run": {"id": 102, "head_sha": "badhead"}}, {"expired": false, "created_at": "2026-12-01T00:00:00Z", "workflow_run": {"id": 101, "head_sha": "prhead"}}]}' > "$GH_DIR/artifacts"
echo '{"head_repository": {"id": 7}, "event": "pull_request", "path": ".github/workflows/release.yml", "head_sha": "badhead"}' > "$GH_DIR/run-102"
echo '{"tree": {"sha": "EDITED"}}' > "$GH_DIR/commit-badhead"
got="$(sh "$S" check o/r "$KEY")"
[ "$got" = 101 ] || fail "a newer refused hit falls through to an older good one, got: $got"
echo "ok: each hit is judged on its own"

setup 101 prhead 7 pull_request false T
got="$(GH_FAIL=1 sh "$S" check o/r "$KEY" 2>"$work/err")" || fail "an API error exits 0"
[ -z "$got" ] || fail "an API error prints nothing: $got"
grep -q '::warning::' "$work/err" || fail "an API error warns: $(cat "$work/err")"
rm "$GH_DIR/commit-prhead"; none "an unreadable PR head"
setup 101 prhead 7 pull_request false T
: > "$GH_CALLS"
for bad in "" short "$KEY$KEY" "$(echo "$KEY" | tr a G)"; do none "key '$bad'" "$bad"; done
got="$(GITHUB_SHA= sh "$S" check o/r "$KEY")"; [ -z "$got" ] || fail "no GITHUB_SHA prints nothing"
got="$(GITHUB_WORKFLOW_REF=garbage sh "$S" check o/r "$KEY")"; [ -z "$got" ] || fail "no workflow path prints nothing"
[ ! -s "$GH_CALLS" ] || fail "a bad key, SHA or workflow makes no call: $(cat "$GH_CALLS")"
rc=0; sh "$S" > /dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "no arguments is a usage error: $rc"
echo "ok: any doubt prints nothing and exits 0"
