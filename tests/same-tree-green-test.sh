#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/same-tree-green.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/same-tree.XXXXXX")"; trap 'rm -rf "$work"' EXIT  # template: 10.9 BSD mktemp requires one

# platform: the stub applies the script's own -q filter with jq, as real gh does, to JSON
#           fixtures in $GH_DIR; the fixtures are what vary per case.
mkdir -p "$work/bin" "$work/fx"
cat > "$work/bin/gh" <<'SH'
#!/bin/sh
[ "${GH_FAIL:-}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
echo "$*" >> "$GH_CALLS"
[ -z "${GH_NOTICE:-}" ] || echo "$GH_NOTICE" >&2
[ "$1" = api ] || { echo "stub gh: unexpected: $*" >&2; exit 3; }
path="$2"; shift 2
[ "$1" = -q ] || { echo "stub gh: expected -q: $*" >&2; exit 3; }
case "$path" in
  repos/o/r/actions/artifacts\?name=same-tree.*\&per_page=100) f=artifacts ;;
  repos/o/r/actions/runs/*/jobs\?per_page=100) f="jobs-$(echo "$path" | cut -d/ -f6)" ;;
  repos/o/r/actions/runs/*) f="run-${path##*/}" ;;
  repos/o/r) f=repo ;;
  *) echo "stub gh: unexpected: $path" >&2; exit 3 ;;
esac
jq -r "$2" "$GH_DIR/$f"
SH
chmod +x "$work/bin/gh"
export GH_DIR="$work/fx" GH_CALLS="$work/calls"
JOBS="build
vm-test"
: > "$GH_CALLS"
PATH="$work/bin:$PATH"; export PATH

mkdir -p "$work/repo/.github/workflows"
cd "$work/repo"
git init -q .
echo "on: push" > .github/workflows/release.yml
git add . && git -c user.name=t -c user.email=t@t commit -q -m c
GITHUB_WORKFLOW_REF=o/r/.github/workflows/release.yml@refs/heads/main
SHIPYARD_VERSION=1.0.941
GITHUB_RUN_ID=999
unset GITHUB_SHA
export GITHUB_WORKFLOW_REF SHIPYARD_VERSION GITHUB_RUN_ID

want="same-tree.$(git rev-parse 'HEAD^{tree}').$(git rev-parse HEAD:.github/workflows/release.yml).1.0.941"
got="$(sh "$S" stamp)"
[ "$got" = "$want" ] || { echo "FAIL stamp: expected $want, got: $got"; exit 1; }
got="$(SHIPYARD_VERSION= sh "$S" stamp)"
[ -z "$got" ] || { echo "FAIL stamp with no SHIPYARD_VERSION must print nothing: $got"; exit 1; }
got="$(GITHUB_WORKFLOW_REF=garbage sh "$S" stamp)"
[ -z "$got" ] || { echo "FAIL stamp with unparseable GITHUB_WORKFLOW_REF must print nothing: $got"; exit 1; }
head="$(git rev-parse HEAD)"
got="$(GITHUB_SHA=0000000000000000000000000000000000000000 sh "$S" stamp)"
[ -z "$got" ] || { echo "FAIL stamp must print nothing when HEAD is not GITHUB_SHA: $got"; exit 1; }
got="$(GITHUB_SHA=$head sh "$S" stamp)"
[ "$got" = "$want" ] || { echo "FAIL stamp when HEAD is GITHUB_SHA: expected $want, got: $got"; exit 1; }

# spec: scripts/policy/explain/same-tree-reuse.md -- the stamp binds the original candidate commit and its regular workflow under the actual workflow directory.
printf 'other\n' > .github/not-a-workflow.yml
printf 'on: pull_request\n' > .github/workflows/release.yml
git add .github
git -c user.name=t -c user.email=t@t commit -qm alternate
replacement=$(git rev-parse HEAD)
got=$(GITHUB_WORKFLOW_REF=o/r/.github/not-a-workflow.yml@refs/heads/main sh "$S" stamp)
[ -z "$got" ] || { echo 'FAIL stamp accepted a path outside .github/workflows';exit 1; }
git reset --quiet --hard "$head"
git replace "$head" "$replacement"
got=$(GITHUB_SHA=$head sh "$S" stamp)
[ "$got" = "$want" ] || { echo "FAIL stamp followed a replaced commit: $got";exit 1; }
git replace -d "$head" >/dev/null
got=$(SHIPYARD_VERSION='1.0.941&name=other' sh "$S" stamp)
[ -z "$got" ] || { echo 'FAIL stamp accepted a malformed installed version';exit 1; }

# platform: jq is absent on 10.9; CI has it. The find cases pipe the stub's fixtures through jq.
if command -v jq >/dev/null 2>&1; then

setup() {
  echo "{\"id\": 7}" > "$GH_DIR/repo"
  echo "{\"total_count\": 1, \"artifacts\": [{\"expired\": $5, \"created_at\": \"2026-11-01T00:00:00Z\", \"workflow_run\": {\"id\": $1}}]}" > "$GH_DIR/artifacts"
  if [ "$4" = null ]; then c=null; else c="\"$4\""; fi
  echo "{\"head_repository\": {\"id\": $2}, \"event\": \"$3\", \"conclusion\": $c, \"path\": \"${7:-.github/workflows/release.yml}\"}" > "$GH_DIR/run-$1"
  echo "{\"total_count\": 2, \"jobs\": [{\"name\": \"build\", \"conclusion\": \"success\"}, {\"name\": \"vm-test\", \"conclusion\": \"$6\"}]}" > "$GH_DIR/jobs-$1"
}
expect_none() {
  got="$(sh "$S" find o/r "$JOBS")"
  [ -z "$got" ] || { echo "FAIL $1: must print nothing, got: $got"; exit 1; }
}

echo '{"id": 7}' > "$GH_DIR/repo"
cat > "$GH_DIR/artifacts" <<'JSON'
{"total_count": 2, "artifacts": [
 {"expired": false, "created_at": "2026-11-01T00:00:00Z", "workflow_run": {"id": 100}},
 {"expired": false, "created_at": "2026-11-02T00:00:00Z", "workflow_run": {"id": 101}}]}
JSON
for id in 100 101; do
  echo '{"head_repository": {"id": 7}, "event": "push", "conclusion": "success", "path": ".github/workflows/release.yml"}' > "$GH_DIR/run-$id"
  echo '{"total_count": 2, "jobs": [{"name": "build", "conclusion": "success"}, {"name": "vm-test", "conclusion": "success"}]}' > "$GH_DIR/jobs-$id"
done
got="$(sh "$S" find o/r "$JOBS")"
[ "$got" = 101 ] || { echo "FAIL find: newest matching run is 101, got: $got"; exit 1; }

setup 101 7 pull_request success false success
got="$(sh "$S" find o/r "$JOBS")"
[ "$got" = 101 ] || { echo "FAIL a pull_request run qualifies, got: $got"; exit 1; }

: > "$GH_CALLS"
for event in schedule workflow_dispatch;do
  force=
  [ "$event" != workflow_dispatch ] || force=true
  got="$(sh "$S" find-for-run "$event" "$force" no o/r "$JOBS")"
  [ -z "$got" ] && [ ! -s "$GH_CALLS" ] || { echo "FAIL forced $event contacted the reuse API"; exit 1; }
done
got="$(sh "$S" find-for-run workflow_dispatch false no o/r "$JOBS")"
[ "$got" = 101 ] || { echo "FAIL ordinary dispatch must preserve available reuse, got: $got"; exit 1; }

setup 101 8 push success false success;           expect_none "fork"
setup 101 7 push failure false success;           expect_none "failed conclusion"
setup 101 7 push null false success;              expect_none "in-progress run"
setup 999 7 push success false success;           expect_none "the current run"
setup 101 7 push success true success;            expect_none "expired artifact"
setup 101 7 push success false skipped;           expect_none "skipped job"
setup 101 7 workflow_dispatch success false success; expect_none "workflow_dispatch"
setup 101 7 push success false success .github/workflows/other.yml; expect_none "another workflow file"
setup 101 7 push success false success
cp "$GH_DIR/jobs-101" "$work/jobs-complete"
printf '%s\n' '{"total_count":101,"jobs":[{"name":"build","conclusion":"success"},{"name":"vm-test","conclusion":"success"}]}' > "$GH_DIR/jobs-101"
expect_none 'truncated jobs response'
printf '%s\n' '{"total_count":3,"jobs":[{"name":"build","conclusion":"success"},{"name":"build","conclusion":"failure"},{"name":"vm-test","conclusion":"success"}]}' > "$GH_DIR/jobs-101"
expect_none 'conflicting results for an exact job name'
cp "$work/jobs-complete" "$GH_DIR/jobs-101"
cp "$GH_DIR/artifacts" "$work/artifacts-complete"
printf '%s\n' '{"total_count":101,"artifacts":[{"expired":false,"created_at":"2026-11-01T00:00:00Z","workflow_run":{"id":101}}]}' > "$GH_DIR/artifacts"
expect_none 'truncated artifacts response'
cp "$work/artifacts-complete" "$GH_DIR/artifacts"
got="$(sh "$S" find o/r "")"
[ -z "$got" ] || { echo "FAIL an empty job list must print nothing: $got"; exit 1; }
got="$(sh "$S" find o/r "

")"
[ -z "$got" ] || { echo "FAIL a blank-only job list must print nothing: $got"; exit 1; }
got="$(sh "$S" find o/r "$JOBS
lint")"
[ -z "$got" ] || { echo "FAIL a required job absent from the run must print nothing: $got"; exit 1; }

setup 101 7 push success false success
got="$(GH_FAIL=1 sh "$S" find o/r "$JOBS" 2>"$work/err")" || { echo "FAIL an API error must exit 0"; exit 1; }
[ -z "$got" ] || { echo "FAIL an API error must print nothing: $got"; exit 1; }
grep -q '::warning::' "$work/err" || { echo "FAIL an API error must warn on stderr: $(cat "$work/err")"; exit 1; }

setup 101 7 push success false success
got="$(GH_NOTICE='A new release of gh is available' sh "$S" find o/r "$JOBS")"
[ "$got" = 101 ] || { echo "FAIL a stderr notice on a successful call must not break the match, got: $got"; exit 1; }

echo '{"total_count": 2, "jobs": [{"name": "build (x86_64)", "conclusion": "success"}, {"name": "vm-test", "conclusion": "success"}]}' > "$GH_DIR/jobs-101"
got="$(sh "$S" find o/r "build (x86_64)
vm-test")"
[ "$got" = 101 ] || { echo "FAIL a job name with spaces must match whole, got: $got"; exit 1; }
got="$(sh "$S" find o/r "build (x86_64)

vm-test")"
[ "$got" = 101 ] || { echo "FAIL blank lines in the job list must be skipped, got: $got"; exit 1; }
echo '{"total_count": 2, "jobs": [{"name": "build", "conclusion": "success"}, {"name": "vm-test", "conclusion": "success"}]}' > "$GH_DIR/jobs-101"
got="$(sh "$S" find o/r "build (x86_64)
vm-test")"
[ -z "$got" ] || { echo "FAIL build (x86_64) absent, only build present, must print nothing: $got"; exit 1; }

: > "$GH_CALLS"
got="$(unset SHIPYARD_VERSION; sh "$S" find o/r "$JOBS")" || { echo "FAIL an empty stamp must exit 0"; exit 1; }
[ -z "$got" ] || { echo "FAIL an empty stamp must print nothing: $got"; exit 1; }
[ ! -s "$GH_CALLS" ] || { echo "FAIL an empty stamp must make no gh call: $(cat "$GH_CALLS")"; exit 1; }

if sh "$S" >/dev/null 2>"$work/err"; then echo "FAIL no arguments must exit non-zero"; exit 1; fi
grep -q 'usage:' "$work/err" || { echo "FAIL no arguments must print usage"; exit 1; }
fi

echo "PASS: same-tree-green"
