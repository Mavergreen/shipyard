#!/usr/bin/env bats
# platform: host-agnostic

setup() {
  HELPER="$BATS_TEST_DIRNAME/../scripts/setup-family-repo.sh"
  WORK="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/setup-family-repo-test.XXXXXX")" && pwd)"
  export STUB="$WORK/stub"
  mkdir -p "$WORK/bin" "$STUB"
  cat > "$WORK/bin/gh" <<'EOF'
#!/bin/sh
fixture_main() {
  if [ ! -d "$STUB/tree/.git" ]; then
    git -C "$STUB/tree" init -q && git -C "$STUB/tree" symbolic-ref HEAD refs/heads/main &&
      git -C "$STUB/tree" add -A &&
      git -C "$STUB/tree" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -qm fixture || return 1
  fi
  git -C "$STUB/tree" rev-parse --verify HEAD
}
case "$1 $2" in
  "repo view") [ -e "$STUB/exists" ]; exit ;;
  "repo create") echo "create $*" >> "$STUB/log"; : > "$STUB/exists"; exit 0 ;;
  "repo clone")
    [ -e "$STUB/noclone" ] && exit 1
    fixture_main >/dev/null && git clone -q "$STUB/tree" "$4" || exit 1
    echo "clone $*" >> "$STUB/log"; exit 0 ;;
esac
case "$1 $2" in
  "pr list") cat "$STUB/prs" 2>/dev/null; exit 0 ;;
  "pr edit")
    echo "pr edit $*" >> "$STUB/log"
    if [ ! -e "$STUB/pr-unchanged" ] && [ -f "$STUB/prs" ];then
      awk -v moved="$3" '$0!=moved' "$STUB/prs" > "$STUB/prs-after"
      mv "$STUB/prs-after" "$STUB/prs"
    fi
    exit 0 ;;

esac
if [ "$1 $2 $3 $4 $5" = "api --method GET --paginate repos/Mavergreen/newthing/pulls" ]; then
  branch=
  for arg do case "$arg" in base=*) branch=${arg#base=};;esac;done
  [ -n "$branch" ] || exit 98
  printf 'paginated %s\n' "$branch" >> "$STUB/pr-reads"
  if [ -f "$STUB/prs" ]; then awk -v branch="$branch" '{print $0 "\t" branch "\tMavergreen/newthing"}' "$STUB/prs"; fi
  [ ! -e "$STUB/pr-partial" ]
  exit
fi
if [ "$1 $2 $3" = "api --paginate repos/Mavergreen/newthing/branches?per_page=100" ];then
  if [ -e "$STUB/branches-denied" ];then echo 'HTTP 403: branch inventory forbidden' >&2;exit 1;fi
  if [ -e "$STUB/branches-partial" ];then printf 'page\t1\nbranch\tmain\t0123456789abcdef0123456789abcdef01234567\n';exit 1;fi
  if [ -f "$STUB/branch-pages" ];then cat "$STUB/branch-pages";exit 0;fi
  main=
  old=
  if [ -e "$STUB/main" ];then
    main=0123456789abcdef0123456789abcdef01234567
    if [ -d "$STUB/tree" ] && [ ! -e "$STUB/clone-drift" ];then main="$(fixture_main)" || exit 1;fi
    if [ -e "$STUB/advance-after-settings" ] && [ -f "$STUB/repo-written" ]; then
      main=1123456789abcdef0123456789abcdef01234567
    fi
  fi
  if [ -f "$STUB/default" ]; then old="$(cat "$STUB/default")";fi
  if [ "$old" = main ] || { [ -e "$STUB/drop-old" ] && [ -f "$STUB/repo-written" ]; }; then old=;fi
  count=0
  [ -z "$main" ] || count=$((count+1))
  [ -z "$old" ] || count=$((count+1))
  printf 'page\t%s\n' "$count"
  [ -z "$main" ] || printf 'branch\tmain\t%s\n' "$main"
  [ -z "$old" ] || printf 'branch\t%s\t0123456789abcdef0123456789abcdef01234567\n' "$old"
  exit 0
fi
if [ "$1" = api ] && [ "$2" = -X ]; then
  case "$4" in
    */branches/main/protection) state=protection ;;
    */actions/permissions/workflow) state=permissions ;;
    */topics) state=topics ;;
    repos/Mavergreen/newthing) state=repo ;;
    *) state=other ;;
  esac
  cat > "$STUB/$state-written"
  printf '%s %s ' "$3" "$4" >> "$STUB/log"
  cat "$STUB/$state-written" >> "$STUB/log"
  exit 0
fi
if [ "$1 $2" = "api repos/Mavergreen/newthing" ]; then
  if [ "$4" = '[.id, .full_name] | @tsv' ];then
    printf '42\tMavergreen/newthing\n'
    exit 0
  fi
  if [ "$4" = .default_branch ]; then cat "$STUB/default" 2>/dev/null || echo main; exit 0;fi
  if [ -e "$STUB/settings-drift" ]; then
    jq -r ".allow_auto_merge=false | $4" "$STUB/repo-written"
  elif [ -e "$STUB/default-drift" ]; then
    jq -r ".default_branch=\"ci\" | $4" "$STUB/repo-written"
  else
    jq -r "(.default_branch //= \"main\") | $4" "$STUB/repo-written"
  fi
  exit
fi
case "$2" in
  */actions/permissions/workflow)
    if [ -e "$STUB/permissions-drift" ]; then
      jq -r ".can_approve_pull_request_reviews=true | $4" "$STUB/permissions-written"
    else
      jq -r "$4" "$STUB/permissions-written"
    fi
    exit ;;
  */branches/main/protection)
    [ ! -e "$STUB/protection-unreadable" ] || exit 1
    jq -r "(.enforce_admins, .allow_force_pushes, .allow_deletions) |= {enabled: .} | .required_status_checks.checks = [.required_status_checks.contexts[] | {context: ., app_id: 1}]" "$STUB/protection-written" > "$STUB/protection-read"
    if [ -e "$STUB/protection-drift" ] || { [ -e "$STUB/protection-late-drift" ] && [ -f "$STUB/repo-written" ]; }; then
      jq -r ".required_status_checks.checks += [{context: \"unexpected\", app_id: 9}] | $4" "$STUB/protection-read"
    else
      jq -r "$4" "$STUB/protection-read"
    fi
    exit ;;
esac
case "$2" in
  */branches/main) [ -e "$STUB/main" ]; exit ;;
  */topics) printf '%s\n' mavergreen mavericks macos osx retrocomputing cli thing; exit 0 ;;
esac
echo "stub gh: unexpected $*" >&2; exit 1
EOF
  chmod +x "$WORK/bin/gh"
  export PATH="$WORK/bin:$PATH"
}
teardown() { rm -rf "$WORK"; }

@test "create makes an empty public repo, wiki off, and settles it without protecting a main it lacks" {
  run sh "$HELPER" create newthing "GNU Thing for Mavericks" cli thing
  [ "$status" -eq 0 ]
  grep -qx 'create repo create Mavergreen/newthing --public --description GNU Thing for Mavericks --disable-wiki' "$STUB/log"
  grep -q '^PATCH repos/Mavergreen/newthing {"visibility":"public","has_issues":true,"has_projects":true,"has_wiki":false,"allow_squash_merge":true,"allow_merge_commit":true,"allow_rebase_merge":true,"allow_auto_merge":true,"delete_branch_on_merge":false}$' "$STUB/log"
  grep -q '^PUT repos/Mavergreen/newthing/actions/permissions/workflow {"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}$' "$STUB/log"
  ! grep -q 'protection' "$STUB/log" || false
  [[ "$output" == *"has no main yet"* ]] || false
  [[ "$output" == *"mavericks-vm-images"* ]] || false
}

@test "create refuses a repo that already exists, and writes nothing" {
  : > "$STUB/exists"
  run sh "$HELPER" create newthing "desc" cli thing
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists; settle it instead"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "settle rejects a denied or unfinished main-branch observation before writing settings" {
  : > "$STUB/exists"; : > "$STUB/branches-denied"
  run sh "$HELPER" settle newthing
  [ "$status" -eq 1 ]
  [[ "$output" == *"complete branch inventory"* ]] || false
  [ ! -e "$STUB/log" ]
  rm "$STUB/branches-denied"
  : > "$STUB/branches-partial"
  run sh "$HELPER" settle newthing
  [ "$status" -eq 1 ]
  [[ "$output" == *"complete branch inventory"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "settle uses exact branch names and the whole complete inventory" {
  : > "$STUB/exists"
  printf 'page\t1\nbranch\tmain-backup\t0123456789abcdef0123456789abcdef01234567\n' > "$STUB/branch-pages"
  run sh "$HELPER" settle newthing Build
  [ "$status" -eq 0 ]
  [[ "$output" == *"has no main yet"* ]] || false
  ! grep -q 'protection' "$STUB/log" || false
  rm "$STUB/log"
  printf 'page\t1\nbranch\tmain\t1123456789abcdef0123456789abcdef01234567\n' >> "$STUB/branch-pages"
  run sh "$HELPER" settle newthing Build
  [ "$status" -eq 0 ]
  grep -q '^PUT repos/Mavergreen/newthing/branches/main/protection ' "$STUB/log"
  rm "$STUB/log"
  printf 'page\t2\nbranch\tmain\t0123456789abcdef0123456789abcdef01234567\n' > "$STUB/branch-pages"
  run sh "$HELPER" settle newthing Build
  [ "$status" -eq 1 ]
  [[ "$output" == *"complete branch inventory"* ]] || false
  [ ! -e "$STUB/log" ]
}

@test "settle with no checks requires what required-checks.sh prints" {
  : > "$STUB/exists"; : > "$STUB/main"
  mkdir -p "$STUB/tree/.github/workflows"
  printf 'on: [push]\njobs:\n  conventions:\n    uses: ./.github/workflows/family-conventions.yml\n' > "$STUB/tree/.github/workflows/conv.yml"
  cat > "$STUB/tree/.github/workflows/ci.yml" <<'YAML'
on: pull_request
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: true
  required:
    name: required (ci)
    needs: build
    if: always()
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with:
          needs: ${{ toJSON(needs) }}
YAML
  run sh "$HELPER" settle newthing
  [ "$status" -eq 0 ]
  grep -q '"delete_branch_on_merge":false,"default_branch":"main"}$' "$STUB/log"
  grep -q 'clone repo clone Mavergreen/newthing .* -- --depth 1 --branch main$' "$STUB/log"
  grep -q '^PUT repos/Mavergreen/newthing/branches/main/protection {"required_status_checks":{"strict":false,"contexts":\["conventions / conventions","required (ci)"\]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null,"allow_force_pushes":false,"allow_deletions":false}$' "$STUB/log"
  [[ "$output" == *"main requires: conventions / conventions; required (ci)"* ]] || false
  [ -z "$(git -C "$BATS_TEST_DIRNAME/.." ls-files --others --exclude-standard)" ]
}

@test "settle with no checks dies, naming the file, when a PR workflow has no gate" {
  : > "$STUB/exists"; : > "$STUB/main"
  mkdir -p "$STUB/tree/.github/workflows"
  printf 'on: pull_request\njobs:\n  build:\n    runs-on: x\n' > "$STUB/tree/.github/workflows/ci.yml"
  run sh "$HELPER" settle newthing
  [ "$status" -eq 1 ]
  [[ "$output" == *"ci.yml"* ]] || false
  [[ "$output" == *"adopt the gate, or name the checks"* ]] || false
  [ "$(cat "$STUB/log" | cut -d' ' -f1 | sort -u)" = clone ]
}

@test "settle with no checks dies when main cannot be cloned" {
  : > "$STUB/exists"; : > "$STUB/main"; : > "$STUB/noclone"
  run sh "$HELPER" settle newthing
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not clone"* ]] || false
}

@test "settle moves open PRs off the old default branch before main takes over" {
  : > "$STUB/exists"; : > "$STUB/main"
  echo ci > "$STUB/default"; printf '1\n4\n' > "$STUB/prs"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 0 ]
  grep -qx 'pr edit pr edit 1 -R Mavergreen/newthing --base main' "$STUB/log"
  grep -qx 'pr edit pr edit 4 -R Mavergreen/newthing --base main' "$STUB/log"
  [ "$(grep -n 'pr edit pr edit 1' "$STUB/log" | cut -d: -f1)" -lt "$(grep -n '"default_branch":"main"' "$STUB/log" | cut -d: -f1)" ]
  [[ "$output" == *"moved 2 open PRs from ci to main"* ]] || false
}

@test "settle must enumerate all old-base PRs and read back their removal before setting main" {
  : > "$STUB/exists"; : > "$STUB/main"
  printf 'ci&bootstrap\n' > "$STUB/default"
  awk 'BEGIN {for(i=1;i<=35;i++)print i}' > "$STUB/prs"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 0 ]
  [ "$(grep -c '^pr edit' "$STUB/log")" -eq 35 ]
  [ "$(grep -c -x 'paginated ci&bootstrap' "$STUB/pr-reads")" -eq 3 ]
  [ ! -s "$STUB/prs" ]
}

@test "settle stops when the old-base PR inventory is partial" {
  : > "$STUB/exists"; : > "$STUB/main"; : > "$STUB/pr-partial"
  printf 'ci\n' > "$STUB/default"; printf '4\n' > "$STUB/prs"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 1 ]
  [ ! -e "$STUB/log" ]
  [[ "$output" == *"could not list all"* ]] || false
}

@test "settle leaves the default alone when a retargeted PR remains on the old branch" {
  : > "$STUB/exists"; : > "$STUB/main"; : > "$STUB/pr-unchanged"
  printf 'ci\n' > "$STUB/default"; printf '4\n' > "$STUB/prs"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 1 ]
  ! grep -q '"default_branch":"main"' "$STUB/log" || false
  [[ "$output" == *"still has open PRs"* ]] || false
}

@test "settle leaves PRs alone when main is already the default" {
  : > "$STUB/exists"; : > "$STUB/main"
  echo main > "$STUB/default"; printf '7\n' > "$STUB/prs"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 0 ]
  ! grep -q 'pr edit' "$STUB/log" || false
}

# spec: scripts/policy/explain/repo-settle-complete.md -- rerunning settle retains the same settings and leaves migrated PRs alone.
@test "repeating settlement leaves the same managed state without moving PRs again" {
  : > "$STUB/exists"; : > "$STUB/main"
  printf 'ci\n' > "$STUB/default"
  printf '4\n' > "$STUB/prs"
  printf 'page\t2\nbranch\tci\t0123456789abcdef0123456789abcdef01234567\nbranch\tmain\t1123456789abcdef0123456789abcdef01234567\n' > "$STUB/branch-pages"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 0 ]
  grep -qx 'pr edit pr edit 4 -R Mavergreen/newthing --base main' "$STUB/log"
  [ ! -s "$STUB/prs" ]
  for state in repo permissions protection;do
    cp "$STUB/$state-written" "$STUB/$state-first"
  done
  jq -er '.default_branch | select(.=="main")' "$STUB/repo-written" > "$STUB/default"
  rm "$STUB/log"
  run sh "$HELPER" settle newthing build
  [ "$status" -eq 0 ]
  ! grep -q '^pr edit' "$STUB/log" || false
  for state in repo permissions protection;do
    cmp "$STUB/$state-first" "$STUB/$state-written"
  done
  grep -q '^branch[[:space:]]ci[[:space:]]' "$STUB/branch-pages"
}

@test "settle's named checks replace the files' and clone nothing" {
  : > "$STUB/exists"; : > "$STUB/main"
  run sh "$HELPER" settle newthing build vm-test
  [ "$status" -eq 0 ]
  grep -q '"contexts":\["build","vm-test"\]' "$STUB/log"
  ! grep -q '^clone' "$STUB/log" || false
}

@test "settle with main but no conventions job or PR workflow leaves main unprotected and says so" {
  : > "$STUB/exists"; : > "$STUB/main"
  mkdir -p "$STUB/tree"
  run sh "$HELPER" settle newthing
  [ "$status" -eq 0 ]
  ! grep -q 'protection' "$STUB/log" || false
  [[ "$output" == *"main is NOT protected"* ]] || false
}

@test "settle validates the live main revision before moving pull requests" {
  : > "$STUB/main"; : > "$STUB/clone-drift"
  mkdir -p "$STUB/tree"
  printf 'ci\n' > "$STUB/default"; printf '9\n' > "$STUB/prs"
  run sh "$HELPER" settle newthing
  [ "$status" -eq 1 ]
  [[ "$output" == *"main changed before required checks could be derived"* ]] || false
  [ "$(cat "$STUB/log" | cut -d' ' -f1 | sort -u)" = clone ]
  grep -qx 9 "$STUB/prs"
}

@test "settle requires readback of repository settings, default branch and Actions permissions" {
  : > "$STUB/main"
  for state in settings-drift default-drift permissions-drift; do
    : > "$STUB/$state"
    run sh "$HELPER" settle newthing "required (ci)"
    [ "$status" -eq 1 ]
    [[ "$output" == *"read back"* ]] || false
    rm "$STUB/$state"
    ! grep -q '^DELETE' "$STUB/log" || false
  done
}

@test "settle requires exact completed protection readback" {
  : > "$STUB/main"; : > "$STUB/protection-drift"
  run sh "$HELPER" settle newthing "required (ci)"
  [ "$status" -eq 1 ]
  [[ "$output" == *"protection requires different checks"* ]] || false
  [ ! -f "$STUB/repo-written" ]
  rm "$STUB/protection-drift"; : > "$STUB/protection-unreadable"
  run sh "$HELPER" settle newthing "required (ci)"
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not read back main's protection"* ]] || false
  rm "$STUB/protection-unreadable"; : > "$STUB/protection-late-drift"
  run sh "$HELPER" settle newthing "required (ci)"
  [ "$status" -eq 1 ]
  [ -f "$STUB/repo-written" ]
  [[ "$output" == *"protection requires different checks"* ]] || false
}

@test "settle requires main to stay fixed and leaves the bootstrap branch present" {
  : > "$STUB/main"; : > "$STUB/advance-after-settings"
  printf 'ci\n' > "$STUB/default"
  run sh "$HELPER" settle newthing "required (ci)"
  [ "$status" -eq 1 ]
  [[ "$output" == *"main changed during settlement"* ]] || false
  rm "$STUB/advance-after-settings" "$STUB/repo-written"; : > "$STUB/drop-old"
  run sh "$HELPER" settle newthing "required (ci)"
  [ "$status" -eq 1 ]
  [[ "$output" == *"bootstrap branch ci disappeared"* ]] || false
  ! grep -q '^DELETE' "$STUB/log" || false
}

@test "a name with a slash, or a missing description, kind or subject, is a usage error" {
  run sh "$HELPER" create Mavergreen/x "desc" cli thing
  [ "$status" -eq 1 ]
  run sh "$HELPER" create newthing
  [ "$status" -eq 2 ]
  run sh "$HELPER" create newthing "desc" cli
  [ "$status" -eq 2 ]
  run sh "$HELPER" frobnicate newthing
  [ "$status" -eq 2 ]
}

@test "settlement review reports the exact main, old base, checks and retention without writes" {
  touch "$STUB/main"
  printf 'ci\n' > "$STUB/default"
  printf '7\n11\n' > "$STUB/prs"
  run sh "$HELPER" settle-review newthing 'required (ci)' 'conventions / conventions'
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" > "$WORK/review"
  sh "$BATS_TEST_DIRNAME/../scripts/policy/format.sh" validate "$WORK/review"
  grep -qx 'identity[[:space:]]execution-authority[[:space:]]none' "$WORK/review"
  grep -qx 'identity[[:space:]]repository-id[[:space:]]42' "$WORK/review"
  grep -qx 'identity[[:space:]]main-revision[[:space:]]0123456789abcdef0123456789abcdef01234567' "$WORK/review"
  grep -qx 'identity[[:space:]]previous-default[[:space:]]ci' "$WORK/review"
  grep -qx 'identity[[:space:]]previous-default-revision[[:space:]]0123456789abcdef0123456789abcdef01234567' "$WORK/review"
  grep -qx 'identity[[:space:]]retarget-pulls[[:space:]]7%0A11' "$WORK/review"
  grep -qx 'identity[[:space:]]required-checks[[:space:]]required (ci)%0Aconventions / conventions' "$WORK/review"
  grep -qx 'identity[[:space:]]retain-previous-default[[:space:]]yes' "$WORK/review"
  [ ! -e "$STUB/log" ]
  [ ! -e "$STUB/repo-written" ]
  [ ! -e "$STUB/protection-written" ]
  [ "$(cat "$STUB/prs")" = "$(printf '7\n11')" ]
}

# spec: scripts/policy/explain/settled-required.md -- automatic legacy discovery and named overrides are different read-only plans.
@test "settlement review discovers the adopted settled context and preserves named overrides" {
  touch "$STUB/main"
  mkdir -p "$STUB/tree/.github/workflows"
  cat > "$STUB/tree/.github/workflows/ingredients-settled.yml" <<'YAML'
on:
  pull_request:
jobs:
  settled:
    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1
YAML
  run sh "$HELPER" settle-review newthing
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" > "$WORK/automatic"
  sh "$BATS_TEST_DIRNAME/../scripts/policy/format.sh" validate "$WORK/automatic"
  grep -Fx "$(printf 'identity\texecution-authority\tnone')" "$WORK/automatic"
  grep -Fx "$(printf 'identity\trequired-checks\tingredients-settled')" "$WORK/automatic"
  [ "$(cut -d' ' -f1 "$STUB/log")" = clone ]

  run sh "$HELPER" settle-review newthing 'required (manual)'
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" > "$WORK/manual"
  sh "$BATS_TEST_DIRNAME/../scripts/policy/format.sh" validate "$WORK/manual"
  grep -Fx "$(printf 'identity\texecution-authority\tnone')" "$WORK/manual"
  grep -Fx "$(printf 'identity\trequired-checks\trequired (manual)')" "$WORK/manual"
  [ "$(cut -d' ' -f1 "$STUB/log")" = clone ]
}
