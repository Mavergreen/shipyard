#!/bin/sh
# platform: host-agnostic
#   usage: setup-family-repo.sh create NAME DESCRIPTION KIND SUBJECT...
#          setup-family-repo.sh settle NAME [CHECK...]
#          setup-family-repo.sh expected
#          create makes Mavergreen/NAME, empty and public, with the family topics, the kind topic KIND
#          and each SUBJECT topic (repo-topics.sh check refuses them, and nothing is created, unless
#          they meet the rule), then settles it. settle writes the family's
#          repo settings, idempotently: public; issues and projects on, wiki off; every merge method and
#          auto-merge allowed; Actions' token read-only and unable to approve pull requests; once main
#          exists, main as the default branch, after moving the open PRs based on the old default to
#          main (deleting a PR's base closes it, and Renovate then ignores that update), and its branch
#          protection. The protection requires each CHECK, or else what required-checks.sh prints for a
#          clone of the repo's main: the conventions job and each PR workflow's required gate. That is
#          read first (it needs a python3 with PyYAML), and if it fails settle dies, having changed nothing.
#          Prints what GitHub's API cannot set. Last, settle reads the repo's
#          topics and exits 1, naming the fix, when repo-topics.sh check refuses them. Needs gh with
#          admin on the repo. expected prints, as one JSON object {"repo":{...},"workflow":{...}} and
#          without gh or the network, the repo settings and Actions token permissions settle writes.
# spec: SKILL.md "Creating a family repo"
set -eu
org=Mavergreen
SELF="$(cd "$(dirname "$0")" && pwd)"
die() { echo "setup-family-repo: $*" >&2; exit 1; }
usage() { echo "usage: setup-family-repo.sh create NAME DESCRIPTION KIND SUBJECT... | settle NAME [CHECK...] | expected" >&2; exit 2; }
json_string() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

expected_repo() {
  printf '{"visibility":"public","has_issues":true,"has_projects":true,"has_wiki":false,'
  printf '"allow_squash_merge":true,"allow_merge_commit":true,"allow_rebase_merge":true,'
  printf '"allow_auto_merge":true,"delete_branch_on_merge":false}'
}
expected_workflow() {
  printf '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}'
}
if [ "${1:-}" = expected ]; then
  [ $# -eq 1 ] || usage
  printf '{"repo":%s,"workflow":%s}\n' "$(expected_repo)" "$(expected_workflow)"
  exit 0
fi
command -v gh >/dev/null 2>&1 || die "needs the gh CLI"
[ $# -ge 2 ] || usage
cmd=$1; name=$2; shift 2
case "$name" in ''|*/*|.*) die "'$name' is not a repo name" ;; esac
repo="$org/$name"

settle() {
  if gh api "repos/$repo/branches/main" --jq .name >/dev/null 2>&1; then main=yes; else main=no; fi
  if [ "$main" = yes ]; then
    # spec: SKILL.md "Creating a family repo" -- the checks are read before anything is written, so a failure here leaves
    #       the repo as it was, never settled but unprotected
    checks="$(printf '%s\n' "$@")"
    if [ $# -eq 0 ]; then
      python3 -c 'import yaml' 2>/dev/null \
        || die "reading main's checks needs a python3 with PyYAML; nothing was changed (or name the checks)"
      tree="$(mktemp -d "${TMPDIR:-/tmp}/settle.XXXXXX")" || die "could not make a temp dir to clone $repo into"
      gh repo clone "$repo" "$tree/clone" -- --depth 1 --branch main >/dev/null \
        || { rm -rf "$tree"; die "could not clone $repo's main"; }
      checks="$(sh "$SELF/required-checks.sh" "$tree/clone")" \
        || { rm -rf "$tree"; die "adopt the gate, or name the checks"; }
      rm -rf "$tree"
    fi
    old="$(gh api "repos/$repo" --jq .default_branch)" || die "could not read $repo's default branch"
    if [ "$old" != main ]; then
      prs="$(gh pr list -R "$repo" --base "$old" --state open --json number --jq '.[].number')" \
        || die "could not list $repo's open PRs on $old"
      n=0
      for p in $prs; do
        gh pr edit "$p" -R "$repo" --base main >/dev/null || die "could not move $repo#$p from $old to main"
        n=$((n + 1))
      done
      echo "setup-family-repo: moved $n open PRs from $old to main, so deleting $old closes none of them"
    fi
  fi
  body="$(expected_repo)"
  [ "$main" = no ] || body="${body%\}},\"default_branch\":\"main\"}"
  printf '%s\n' "$body" | gh api -X PATCH "repos/$repo" --input - >/dev/null || die "could not write $repo's settings"
  printf '%s\n' "$(expected_workflow)" \
    | gh api -X PUT "repos/$repo/actions/permissions/workflow" --input - >/dev/null \
    || die "could not write $repo's Actions token permissions"
  echo "setup-family-repo: $repo is public, with the family's merge, auto-merge and Actions settings"

  if [ "$main" = no ]; then
    echo "setup-family-repo: $repo has no main yet: settle it again once main exists, to protect main"
  else
    if [ -z "$checks" ]; then
      echo "setup-family-repo: main is NOT protected: $repo's main has no conventions job or PR workflow" \
        "to read checks from (or name the checks)"
    else
      ctx="$(printf '%s\n' "$checks" | while IFS= read -r c; do json_string "$c"; echo; done | paste -sd, -)"
      printf '{"required_status_checks":{"strict":false,"contexts":[%s]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null,"allow_force_pushes":false,"allow_deletions":false}\n' "$ctx" \
        | gh api -X PUT "repos/$repo/branches/main/protection" --input - >/dev/null \
        || die "could not protect $repo's main"
      echo "setup-family-repo: main requires: $(printf '%s\n' "$checks" | paste -sd';' - | sed 's/;/; /g')"
    fi
  fi
  cat <<EOF
setup-family-repo: by hand, since GitHub's API cannot set them:
  - if a workflow runs Mavergreen/mavericks-vm, give $name Write on the mavericks-vm-images package:
    https://github.com/orgs/$org/packages/container/mavericks-vm-images/settings
  - if a workflow runs the pins bot, add $name to the mavergreen-pins-bot installation:
    https://github.com/organizations/$org/settings/installations
EOF
  topics="$(gh api "repos/$repo/topics" --jq '.names[]')" || die "could not read $repo's topics"
  if ! sh "$SELF/repo-topics.sh" check "$name" $topics; then
    echo "setup-family-repo: $repo's topics do not meet the family rule; fix them, then settle again:" >&2
    echo "  gh repo edit $repo --add-topic <topic> --remove-topic <topic>" >&2
    exit 1
  fi
}

case "$cmd" in
  create)
    [ $# -ge 3 ] && [ -n "$1" ] || usage
    desc=$1; shift
    topics="$(sh "$SELF/repo-topics.sh" family | paste -sd' ' -) $*"
    sh "$SELF/repo-topics.sh" check "$name" $topics || die "fix the topics; nothing was created"
    if gh repo view "$repo" --json name >/dev/null 2>&1; then die "$repo already exists; settle it instead"; fi
    gh repo create "$repo" --public --description "$desc" --disable-wiki >/dev/null || die "could not create $repo"
    echo "setup-family-repo: created $repo (empty)"
    names="$(for t in $topics; do json_string "$t"; echo; done | paste -sd, -)"
    printf '{"names":[%s]}\n' "$names" | gh api -X PUT "repos/$repo/topics" --input - >/dev/null \
      || die "could not write $repo's topics"
    echo "setup-family-repo: $repo's topics: $topics"
    settle ;;
  settle)
    settle "$@" ;;
  *) usage ;;
esac
