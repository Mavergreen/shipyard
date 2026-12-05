#!/usr/bin/env bats
# platform: host-agnostic

setup() {
  CHECKS="$BATS_TEST_DIRNAME/../scripts/required-checks.sh"
  REPO="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/required-checks-test.XXXXXX")" && pwd)"
  mkdir -p "$REPO/.github/workflows"
  git -C "$REPO" init -q
}
teardown() { rm -rf "$REPO"; }

wf() {
  cat > "$REPO/.github/workflows/$1"
  git -C "$REPO" add ".github/workflows/$1"
}

build_job() {
  printf '  build:\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n'
}

gate() {
  printf '  required:\n    name: required (%s)\n    needs: [build]\n    if: always()\n    runs-on: ubuntu-latest\n    steps:\n      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1\n        with:\n          needs: ${{ toJSON(needs) }}\n' "$1"
}

@test "map on: with pull_request is gated" {
  { printf 'on:\n  push:\n    branches: [main]\n  pull_request:\njobs:\n  build:\n    runs-on: ubuntu-latest\n'; gate ci; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "required (ci)" ]
}

@test "scalar on: pull_request is gated" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate scalar; } | wf scalar.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "required (scalar)" ]
}

@test "list on: [push, pull_request] is gated" {
  { printf 'on: [push, pull_request]\njobs:\n'; build_job; gate listy; } | wf listy.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "required (listy)" ]
}

@test "pull_request only in a comment is not PR-triggered" {
  printf 'on:\n  push:\n  # pull_request:\njobs:\n  build:\n    runs-on: ubuntu-latest\n' | wf pushy.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a conventions caller yields its job key" {
  printf 'on: [push]\njobs:\n  conventions:\n    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1\n' | wf conv.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "conventions / conventions" ]
}

@test "a pull_request conventions caller needs no gate job" {
  printf 'on:\n  pull_request:\njobs:\n  conventions:\n    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1\n' | wf conventions.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "conventions / conventions" ]
}

@test "a conventions caller that also has real PR jobs still needs its gate" {
  printf 'on: pull_request\njobs:\n  conventions:\n    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1\n  build:\n    runs-on: ubuntu-latest\n' | wf conventions.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"conventions.yml"* ]] || false
}

@test "a conventions caller with a name: uses it" {
  printf 'on: [push]\njobs:\n  conv:\n    name: Family conventions\n    uses: ./.github/workflows/family-conventions.yml\n' | wf conv.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "Family conventions / conventions" ]
}

@test "output is sorted and combines both kinds" {
  printf 'on: [push]\njobs:\n  conventions:\n    uses: ./.github/workflows/family-conventions.yml\n' | wf conv.yml
  { printf 'on: pull_request\njobs:\n'; build_job; gate zed; } | wf zed.yml
  { printf 'on: pull_request\njobs:\n'; build_job; gate alpha; } | wf alpha.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "conventions / conventions
required (alpha)
required (zed)" ]
}

@test "a PR workflow without a gate fails naming the file" {
  printf 'on: pull_request\njobs:\n  build:\n    runs-on: ubuntu-latest\n' | wf nogate.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"nogate.yml"* ]] || false
}

@test "a gate with the wrong name fails naming the file" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate other; } | wf wrong.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"wrong.yml"* ]] || false
}

@test "a file that does not parse fails naming the file" {
  printf 'on: [unclosed\n  jobs: {\n' | wf broken.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"broken.yml"* ]] || false
}

@test "untracked workflows are ignored" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci; } | wf ci.yml
  printf 'on: pull_request\njobs:\n  build:\n    runs-on: ubuntu-latest\n' > "$REPO/.github/workflows/untracked.yml"
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "required (ci)" ]
}

@test "a directory that is not a git checkout is an error" {
  rm -rf "$REPO/.git"
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 2 ]
}

@test "a caller of shipyard's ingredients-settled adds the ingredients-settled context" {
  printf 'on: [push]\njobs:\n  settled:\n    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1\n' | wf ingredients-settled.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "ingredients-settled" ]
}

@test "ingredients-settled sorts among the other contexts" {
  printf 'on: [push]\njobs:\n  settled:\n    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1\n' | wf ingredients-settled.yml
  printf 'on: [push]\njobs:\n  conventions:\n    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1\n' | wf conv.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "conventions / conventions
ingredients-settled" ]
}

@test "a commented-out ingredients-settled call yields nothing" {
  printf 'on: [push]\njobs:\n  build:\n    runs-on: ubuntu-latest\n  # settled:\n  #   uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1\n' | wf ingredients-settled.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a workflow of that name that does not call shipyard's yields nothing" {
  printf 'on: [push]\njobs:\n  settled:\n    uses: ./.github/workflows/other.yml\n' | wf ingredients-settled.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "both callers and a gated release yield exactly three contexts, with no gate demanded of the settled caller" {
  printf 'on:\n  pull_request:\n  schedule:\n    - cron: "17 * * * *"\njobs:\n  settled:\n    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1\n' | wf ingredients-settled.yml
  printf 'on: [push]\njobs:\n  conventions:\n    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1\n' | wf conventions.yml
  { printf 'on: pull_request\njobs:\n  build:\n    runs-on: ubuntu-latest\n'; gate release; } | wf release.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "conventions / conventions
ingredients-settled
required (release)" ]
}

@test "a settled caller that also has real PR jobs still needs its gate" {
  printf 'on: pull_request\njobs:\n  settled:\n    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1\n  build:\n    runs-on: ubuntu-latest\n' | wf ingredients-settled.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"ingredients-settled.yml"* ]] || false
}

@test "native discovery is independent of a broken PyYAML installation" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate native; } | wf native.yml
  mkdir "$REPO/no-yaml"
  printf 'raise ImportError("blocked reference parser")\n' > "$REPO/no-yaml/yaml.py"
  run env PYTHONPATH="$REPO/no-yaml" sh "$CHECKS" "$REPO"
  [ "$status" -eq 0 ]
  [ "$output" = "required (native)" ]
}

@test "duplicate workflow keys cannot silently replace required-check wiring" {
  { printf 'on: push\non: pull_request\njobs:\n'; build_job; gate duplicate; } | wf duplicate.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"duplicate"* ]] || false
}

@test "another organization's similarly named workflow cannot exempt the required gate" {
  printf 'on: pull_request\njobs:\n  bypass:\n    uses: Elsewhere/untrusted/.github/workflows/family-conventions.yml@v1\n' | wf impostor.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"impostor.yml"* ]] || false
}

@test "invalid trigger types cannot turn the required set into empty success" {
  printf 'on: false\njobs:\n  build:\n    runs-on: ubuntu-latest\n' | wf invalid.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid.yml"* ]] || false
}

@test "an empty job mapping cannot certify an empty check set" {
  printf 'on: push\njobs: {}\n' | wf empty.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"empty.yml"* ]] || false
}


@test "a required job cannot omit another declared job" {
  { printf 'on: pull_request\njobs:\n'; build_job; printf '  tests:\n    runs-on: ubuntu-latest\n'; gate ci; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"every other job"* ]] || false
}

@test "a required job needs the always gate even after a failed dependency" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci | sed 's/always()/success()/'; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"after failed dependencies"* ]] || false
}

@test "the required gate must receive the current exact needs context" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci | sed 's/toJSON(needs)/toJSON(inputs)/'; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"toJSON(needs)"* ]] || false
}

@test "a lookalike required action and a conditional verified action cannot certify the gate" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci | sed 's@Mavergreen/shipyard@Other/untrusted@'; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"registered shared required-gate action"* ]] || false
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci | sed 's/        with:/        if: ${{ false }}\
        with:/'; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"gate action must run and fail normally"* ]] || false
}

@test "the workflow rule uses the same source-bound discovery verdict" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci; } | wf ci.yml
  parent="$BATS_TEST_DIRNAME/../scripts/policy"
  snapshot=$BATS_TEST_TMPDIR/source
  sh "$parent/snapshot.sh" --root "$REPO" --out "$snapshot"
  run sh "$parent/workflow/required-gate-check.sh" required-gate-complete --root "$REPO" --snapshot "$snapshot" --kind product
  [ "$status" -eq 0 ]
  [[ "$output" == *$'result\trequired-gate-complete\tpass\t.'* ]] || false
  printf '\n# mutate the checkout after capture\n' >> "$REPO/.github/workflows/ci.yml"
  run sh "$parent/workflow/required-gate-check.sh" required-gate-complete --root "$REPO" --snapshot "$snapshot" --kind product
  [ "$status" -eq 0 ]
  [[ "$output" == *$'result\trequired-gate-complete\tblocked\t.'* ]] || false
}

@test "a local lookalike action is never accepted by its path alone" {
  { printf 'on: pull_request\njobs:\n'; build_job; gate ci | sed 's#Mavergreen/shipyard/\.github/actions/required-gate@v1#./.github/actions/required-gate#'; } | wf ci.yml
  run sh "$CHECKS" "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"required checkout of the current source"* ]] || false
}
