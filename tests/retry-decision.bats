# platform: host-agnostic
setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  PATH="$STUBS:$PATH"
}
stub_git() {
  printf '#!/bin/sh\n%s\n' "$1" > "$STUBS/git"
  chmod +x "$STUBS/git"
}
stub_tags() {
  stub_git "for a in \"\$@\"; do
  case \"\$a\" in
$(for t in "$@"; do printf '    refs/tags/%s) echo "abc123\t%s"; exit 0 ;;\n' "$t" "$t"; done)
  esac
done
exit 0"
}
decide() { sh "$ROOT/scripts/retry-decision.sh" "$@"; }

@test "taken tag on main retries" {
  stub_tags 1.0.0-mavericks.2
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main false
  [ "$status" -eq 0 ]
  [ "$output" = "RETRY" ]
}

@test "empty reconcile (a push) on main retries" {
  stub_tags 1.0.0-mavericks.2
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main ""
  [ "$output" = "RETRY" ]
}

@test "no tag, no retry" {
  stub_git 'exit 0'
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main false
  [ "$status" -eq 0 ]
  [ "$output" = "SKIP=tag-free" ]
}

@test "a longer tag sharing the prefix is not this tag" {
  stub_tags 1.0.0-mavericks.22
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main false
  [ "$status" -eq 0 ]
  [ "$output" = "SKIP=tag-free" ]
}

@test "branch never retries" {
  stub_git 'echo "git must not be asked" >&2; exit 9'
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/x false
  [ "$status" -eq 0 ]
  [ "$output" = "SKIP=not-main" ]
}

@test "reconcile run never retries" {
  stub_git 'echo "git must not be asked" >&2; exit 9'
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main true
  [ "$status" -eq 0 ]
  [ "$output" = "SKIP=reconcile-run" ]
}

@test "ls-remote failure is an error" {
  stub_git 'exit 128'
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main false
  [ "$status" -eq 1 ]
}

@test "wrong argument count is an error" {
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main
  [ "$status" -eq 1 ]
}

@test "an unexpected reconcile value is an error" {
  stub_git 'exit 0'
  run decide 1.0.0-mavericks.2 https://example.invalid/r refs/heads/main maybe
  [ "$status" -eq 1 ]
}

@test "own-release: a tag on this run's own commit is the release, not a race" {
  stub_tags 1.0.0-mavericks.4
  run decide --head abc123 1.0.0-mavericks.4 https://example.invalid/r refs/heads/main ""
  [ "$status" -eq 0 ]
  [ "$output" = "SKIP=own-release" ]
}

@test "own-release: a tag on another commit still retries" {
  stub_tags 1.0.0-mavericks.4
  run decide --head def456 1.0.0-mavericks.4 https://example.invalid/r refs/heads/main ""
  [ "$output" = "RETRY" ]
}

@test "own-release: an annotated tag is compared by the commit it peels to" {
  stub_git 'printf "tagobj\trefs/tags/1.0.0-mavericks.4\nabc123\trefs/tags/1.0.0-mavericks.4^{}\n"'
  run decide --head abc123 1.0.0-mavericks.4 https://example.invalid/r refs/heads/main ""
  [ "$output" = "SKIP=own-release" ]
  run decide --head tagobj 1.0.0-mavericks.4 https://example.invalid/r refs/heads/main ""
  [ "$output" = "RETRY" ]
}

@test "own-release: --head without a value is a usage error" {
  run decide --head
  [ "$status" -eq 1 ]
}

@test "declared: a dispatch input the release workflow declares, and one it does not" {
  printf 'on:\n  push:\n  workflow_dispatch:\n    inputs:\n      reconcile:\n        type: boolean\n' > "$BATS_TEST_TMPDIR/r.yml"
  run sh "$ROOT/scripts/workflow-declares-input.sh" "$BATS_TEST_TMPDIR/r.yml" reconcile
  [ "$status" -eq 0 ]
  printf 'on:\n  push:\n  workflow_dispatch:\n' > "$BATS_TEST_TMPDIR/n.yml"
  run sh "$ROOT/scripts/workflow-declares-input.sh" "$BATS_TEST_TMPDIR/n.yml" reconcile
  [ "$status" -eq 1 ]
  printf 'on: [push, workflow_dispatch]\n' > "$BATS_TEST_TMPDIR/l.yml"
  run sh "$ROOT/scripts/workflow-declares-input.sh" "$BATS_TEST_TMPDIR/l.yml" reconcile
  [ "$status" -eq 1 ]
  run sh "$ROOT/scripts/workflow-declares-input.sh" "$BATS_TEST_TMPDIR/missing.yml" reconcile
  [ "$status" -eq 2 ]
}

@test "declared: no PyYAML is unreadable (exit 2, naming it), never not-declared" {
  printf 'on:\n  workflow_dispatch:\n' > "$BATS_TEST_TMPDIR/n.yml"
  mkdir -p "$BATS_TEST_TMPDIR/noyaml"
  printf 'raise ImportError("No module named yaml")\n' > "$BATS_TEST_TMPDIR/noyaml/yaml.py"
  py="$(command -v python3)"
  printf '#!/bin/sh\nPYTHONPATH="%s" exec "%s" "$@"\n' "$BATS_TEST_TMPDIR/noyaml" "$py" > "$STUBS/python3"
  chmod +x "$STUBS/python3"
  run sh "$ROOT/scripts/workflow-declares-input.sh" "$BATS_TEST_TMPDIR/n.yml" reconcile
  [ "$status" -eq 2 ]
  printf "%s" "$output" | grep -q "PyYAML is not installed"
}
