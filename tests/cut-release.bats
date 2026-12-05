#!/usr/bin/env bats
# platform: host-agnostic

setup() {
  HELPER="$BATS_TEST_DIRNAME/../scripts/cut-release.sh"
  WORK="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/cut-release-test.XXXXXX")" && pwd)"
  export STUB="$WORK/stub" CUT_RELEASE_POLL=0 CUT_RELEASE_WAIT=0
  mkdir -p "$WORK/bin" "$STUB"
  cat > "$WORK/bin/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "api --method")
    if [ "$3" = POST ]; then
      printf 'dispatch %s\n' "$*" >> "$STUB/log"
      cat "$STUB/receipt"
      exit 0
    fi
    if [ "$3" = GET ] && [ "$4" = repos/Mavergreen/thing ]; then
      cat "$STUB/repository-id"; exit 0
    fi
    if [ "$3" = GET ] && [ "$4" = repos/Mavergreen/thing/git/refs/heads/main ]; then
      cat "$STUB/ref-head"; exit 0
    fi
    if [ "$3" = GET ] && [ "$4" = repos/Mavergreen/thing/contents/.github/workflows/release.yml ]; then
      printf '%s\n' "$6" > "$STUB/workflow-ref"
      cat "$STUB/release.yml"; exit 0
    fi
    if [ "$3" = GET ] && [ "$4" = repos/Mavergreen/thing/releases ]; then
      n=$(cat "$STUB/views" 2>/dev/null || echo 0)
      echo $((n + 1)) > "$STUB/views"
      if [ "$n" -eq 0 ]; then cat "$STUB/before" 2>/dev/null; else cat "$STUB/after" 2>/dev/null; fi
      exit 0
    fi
    ;;
esac
case "$1 $2" in
  "api repos/Mavergreen/thing/git/ref/tags/"*)
    printf 'commit %s\n' "$(cat "$STUB/tag-head")"
    exit 0 ;;
  "run list") case "$*" in *workflow_dispatch*) cat "$STUB/newrun" 2>/dev/null ;; *) cat "$STUB/inflight" 2>/dev/null ;; esac; exit 0 ;;
  "api --method")
    [ "$3:$4:$5" = 'GET:--paginate:repos/Mavergreen/thing/actions/workflows/release.yml/runs' ] || exit 97
    for arg in "$@"; do
      case "$arg" in
        branch=*) printf '%s\n' "$arg" >> "$STUB/queue-ref" ;;
        status=*) state=${arg#status=} ;;
      esac
    done
    if [ -f "$STUB/queue-$state" ]; then
      cat "$STUB/queue-$state"
    elif [ "$state" = in_progress ] && [ -f "$STUB/inflight" ]; then
      printf 'total 1\n'
      sed 's/^/run /' "$STUB/inflight"
    else
      printf 'total 0\n'
    fi
    exit 0 ;;
  "api repos/Mavergreen/thing/contents/.github/workflows/release.yml?ref=main") base64 < "$STUB/release.yml"; exit 0 ;;
  "release view") n=$(cat "$STUB/views" 2>/dev/null || echo 0); echo $((n + 1)) > "$STUB/views"
    if [ "$n" -eq 0 ]; then cat "$STUB/before" 2>/dev/null; else cat "$STUB/after" 2>/dev/null; fi; exit 0 ;;
  "workflow run") echo "dispatch $*" >> "$STUB/log"; exit 0 ;;
  "run watch") exit 1 ;;
  "run view") case "$*" in
      *"--json status"*) n=$(cat "$STUB/polls" 2>/dev/null || echo 0); echo $((n + 1)) > "$STUB/polls"
        sed -n "$((n + 1))p" "$STUB/states" 2>/dev/null | grep . || echo completed ;;
      *"--json conclusion"*) cat "$STUB/conclusion" 2>/dev/null || echo success ;;
      *"--json headSha"*) cat "$STUB/run-head" ;;
      *) echo "  build: failure" ;;
    esac; exit 0 ;;
esac
echo "stub gh: unexpected $*" >&2; exit 1
EOF
  chmod +x "$WORK/bin/gh"
  # platform: the system base64 where there is one, since 10.9's reads -d as debug, not decode,
  #           and a base64 earlier on PATH could hide that.
  [ ! -x /usr/bin/base64 ] || ln -s /usr/bin/base64 "$WORK/bin/base64"
  export PATH="$WORK/bin:$PATH"
  echo 4242 > "$STUB/newrun"
  echo 4242 > "$STUB/receipt"
  echo aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa > "$STUB/run-head"
  cp "$STUB/run-head" "$STUB/tag-head"
  echo 1.0-mavericks.1 > "$STUB/before"
}
teardown() { rm -rf "$WORK"; }

dispatch_inputs() {  # the release.yml's workflow_dispatch inputs, one name per argument
  { printf 'name: release\non:\n  push:\n    branches: [main]\n  workflow_dispatch:\n'
    if [ $# -gt 0 ]; then printf '    inputs:\n'; for i in "$@"; do printf '      %s:\n        type: boolean\n' "$i"; done; fi
    printf 'jobs:\n  build:\n    runs-on: macos-26\n'; } > "$STUB/release.yml"
}

@test "asks for a publish through local_release, and reports the tag it published" {
  dispatch_inputs local_release
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 0 ]
  grep -Fq 'dispatch api --method POST repos/Mavergreen/thing/actions/workflows/release.yml/dispatches' "$STUB/log"
  grep -Fq 'ref=main -f inputs[local_release]=true' "$STUB/log"
  [[ "$output" == *"released 1.0-mavericks.2: https://github.com/Mavergreen/thing/releases/tag/1.0-mavericks.2"* ]] || false
}

@test "uses repackage where that is the repo's publish-anyway input, ignoring reconcile" {
  dispatch_inputs repackage reconcile
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 0 ]
  grep -Fq 'ref=main -f inputs[repackage]=true' "$STUB/log"
}

@test "honors --ref when reading, checking and dispatching a release input" {
  dispatch_inputs release
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing --ref topic/release
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/workflow-ref")" = 'ref=topic/release' ]
  [ "$(sort -u "$STUB/queue-ref")" = 'branch=topic/release' ]
  [ "$(wc -l < "$STUB/queue-ref" | tr -d ' ')" -eq 5 ]
  grep -Fq 'ref=topic/release -f inputs[release]=true' "$STUB/log"
}

@test "dispatches plainly where the release.yml declares no input" {
  dispatch_inputs
  echo 20261018.1 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 0 ]
  grep -Fq 'ref=main --jq .workflow_run_id' "$STUB/log"
}

@test "--if-needed dispatches plainly, and a run that publishes nothing is fine" {
  dispatch_inputs local_release
  echo 1.0-mavericks.1 > "$STUB/after"
  run sh "$HELPER" thing --if-needed
  [ "$status" -eq 0 ]
  grep -Fq 'ref=main --jq .workflow_run_id' "$STUB/log"
  [[ "$output" == *"published nothing: none was needed"* ]] || false
}

@test "a requested publish that publishes nothing fails" {
  dispatch_inputs local_release
  echo 1.0-mavericks.1 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"passed but published nothing"* ]] || false
}

@test "refuses while a run is in flight, and dispatches nothing" {
  dispatch_inputs local_release
  echo '777 in_progress' > "$STUB/inflight"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"777 in_progress"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "a failed run fails, naming the run and its failed jobs" {
  dispatch_inputs local_release
  echo failure > "$STUB/conclusion"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"run 4242 ended failure"* ]] || false
  [[ "$output" == *"build: failure"* ]] || false
}

@test "usage errors exit 2" {
  run sh "$HELPER"
  [ "$status" -eq 2 ]
  run sh "$HELPER" Mavergreen/thing
  [ "$status" -eq 2 ]
  run sh "$HELPER" thing --frobnicate
  [ "$status" -eq 2 ]
}

@test "a run that waits long in the queue is waited out, not reported failed" {
  dispatch_inputs local_release
  printf 'queued\nqueued\nin_progress\ncompleted\n' > "$STUB/states"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/polls")" -ge 4 ]
  [[ "$output" == *"released 1.0-mavericks.2"* ]] || false
}

@test "refuses a release queued behind newer history" {
  dispatch_inputs local_release
  printf 'total 1\nrun 77 queued\n' > "$STUB/queue-queued"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"77 queued"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "does not dispatch when a paginated active-run inventory is incomplete" {
  dispatch_inputs local_release
  printf 'total 2\nrun 77 queued\n' > "$STUB/queue-queued"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not verify the release run queue"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "does not dispatch when the active-run inventory contains contradictory state" {
  dispatch_inputs local_release
  printf 'total 1\nrun 77 in_progress\n' > "$STUB/queue-queued"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not verify the release run queue"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "publishes the release-run guard in the policy registry" {
  sh "$BATS_TEST_DIRNAME/../scripts/policy-check.sh" --list |
    awk -F '\t' '$1=="release-run-lock" && $2=="implemented" {n++} END{exit n!=1}'
}

@test "watches the submitted run from GitHub's dispatch receipt" {
  dispatch_inputs local_release
  echo 9999 > "$STUB/newrun"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 0 ]
  [[ "$output" == *"/actions/runs/4242"* ]] || false
  [[ "$output" != *"/actions/runs/9999"* ]] || false
}

@test "a dispatch without a receipt is not retried or attributed to a different run" {
  dispatch_inputs local_release
  : > "$STUB/receipt"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"dispatch receipt"* ]] || false
  [[ "$output" != *"released 1.0-mavericks.2"* ]] || false
  [ "$(grep -c '^dispatch ' "$STUB/log")" -eq 1 ]
}

@test "a new release for a different commit does not satisfy a requested publish" {
  dispatch_inputs local_release
  echo 1.0-mavericks.2 > "$STUB/after"
  echo bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb > "$STUB/tag-head"
  run sh "$HELPER" thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not match the run commit"* ]] || false
}

@test "a workflow dispatch declared in flow form is recognized" {
  printf 'on: {workflow_dispatch: {}}\njobs: {}\n' > "$STUB/release.yml"
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing
  [ "$status" -eq 0 ]
  [[ "$output" == *"released 1.0-mavericks.2"* ]] || false
}

@test "cut-release-shared is registered at the release operation" {
  sh "$BATS_TEST_DIRNAME/../scripts/policy-check.sh" --list |
    awk -F '\t' '$1=="cut-release-shared" && $2=="implemented" {n++} END{exit n!=1}'
}

release_preflight() {
  root=$WORK/source
  mkdir "$root"
  git -C "$root" init -q
  mkdir -p "$root/.github/workflows"
  cp "$STUB/release.yml" "$root/.github/workflows/release.yml"
  git -C "$root" add -A
  git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false \
    -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm initial
  revision=$(git -C "$root" rev-parse HEAD)
  sh "$BATS_TEST_DIRNAME/../scripts/policy/snapshot.sh" --root "$root" --out "$WORK/snapshot"
  snapshot=$(shasum -a 256 < "$WORK/snapshot")
  snapshot=${snapshot%% *}
  printf '42\n' > "$STUB/repository-id"
  printf '%s\n' "$revision" > "$STUB/ref-head"
  cp "$STUB/ref-head" "$STUB/run-head"
  cp "$STUB/ref-head" "$STUB/tag-head"
  {
    printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\trelease\n'
    printf 'identity\trepository\tMavergreen/thing\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n'
    printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\trelease-publish\nend\t8\n' "$revision" "$revision" "$snapshot"
  } > "$WORK/proposal"
  {
    printf 'schema\tshipyard-lifecycle-observation/v1\n'
    printf 'identity\trepository\tMavergreen/thing\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n'
    printf 'identity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$revision" "$(date +%s)"
    printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\ncoverage\treleases\tcomplete\nrelease\t42\nend\t10\n'
  } > "$WORK/observed"
}

@test "optional lifecycle preflight measures an immutable workflow and dispatches the matching branch" {
  dispatch_inputs local_release
  release_preflight
  echo 1.0-mavericks.2 > "$STUB/after"
  run sh "$HELPER" thing --preflight "$root" "$WORK/proposal" "$WORK/observed"
  [[ "$status" -eq 0 && "$output" == *"released 1.0-mavericks.2"* ]] || false
  [ "$(cat "$STUB/workflow-ref")" = "ref=$revision" ]
  grep -Fq 'ref=main -f inputs[local_release]=true' "$STUB/log"
}

@test "optional lifecycle preflight rejects stale evidence and changed branch or repository before dispatch" {
  dispatch_inputs local_release
  release_preflight
  printf '43\n' > "$STUB/repository-id"
  run sh "$HELPER" thing --preflight "$root" "$WORK/proposal" "$WORK/observed"
  [[ "$status" -eq 1 && "$output" == *"repository identity differs"* ]] || false
  [ ! -e "$STUB/log" ]
  printf '42\n' > "$STUB/repository-id"
  printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' > "$STUB/ref-head"
  run sh "$HELPER" thing --preflight "$root" "$WORK/proposal" "$WORK/observed"
  [[ "$status" -eq 1 && "$output" == *"branch commit differs"* ]] || false
  [ ! -e "$STUB/log" ]
  cp "$STUB/run-head" "$STUB/ref-head"
  awk 'BEGIN{FS=OFS="\t"} $2=="sampled-at"{$3=1} {print}' "$WORK/observed" > "$WORK/stale"
  run sh "$HELPER" thing --preflight "$root" "$WORK/proposal" "$WORK/stale"
  [[ "$status" -eq 1 && "$output" == *"lifecycle preflight"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "optional lifecycle preflight checks the actual run commit even when nothing publishes" {
  dispatch_inputs local_release
  release_preflight
  printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' > "$STUB/run-head"
  cp "$STUB/before" "$STUB/after"
  run sh "$HELPER" thing --if-needed --preflight "$root" "$WORK/proposal" "$WORK/observed"
  [[ "$status" -eq 1 && "$output" == *"run 4242 used a different commit"* ]] || false
  [ -e "$STUB/log" ]
}
