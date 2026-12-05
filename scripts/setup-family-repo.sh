#!/bin/sh
# platform: host-agnostic
#   usage: setup-family-repo.sh create NAME DESCRIPTION KIND SUBJECT...
#          setup-family-repo.sh settle NAME [CHECK...]
#          setup-family-repo.sh create-plan NAME DESCRIPTION KIND SUBJECT...
#          create makes Mavergreen/NAME, empty and public, with the family topics, the kind topic KIND
#          and each SUBJECT topic (repo-topics.sh check refuses them, and nothing is created, unless
#          they meet the rule), then settles it. settle writes the family's
#          repo settings, idempotently: public; issues and projects on, wiki off; every merge method and
#          auto-merge allowed; Actions' token read-only and unable to approve pull requests; once main
#          exists, main as the default branch, after moving the open PRs based on the old default to
#          main (deleting a PR's base closes it, and Renovate then ignores that update), and its branch
#          protection. The protection requires each CHECK, or else what required-checks.sh prints for a
#          clone of the repo's main: the conventions job and each PR workflow's required gate. If that
#          fails, settle dies. Prints what GitHub's API cannot set. Last, settle reads the repo's
#          topics and exits 1, naming the fix, when repo-topics.sh check refuses them. Needs gh with
#          admin on the repo.
# spec: SKILL.md "Creating a family repo"
set -eu
org=Mavergreen
SELF="$(cd "$(dirname "$0")" && pwd)"
die() { echo "setup-family-repo: $*" >&2; exit 1; }
usage() { echo "usage: setup-family-repo.sh create|create-plan NAME DESCRIPTION KIND SUBJECT... | settle NAME [CHECK...]" >&2; exit 2; }
[ $# -ge 2 ] || usage
cmd=$1; name=$2; shift 2
case "$name" in ''|*/*|.*) die "'$name' is not a repo name" ;; esac
repo="$org/$name"

expected_topics=
topics_json() {
  LC_ALL=C awk 'BEGIN{printf "{\"names\":["} {if(NR>1)printf ",";printf "\"%s\"",$0} END{print "]}"}'
}

json_string() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

# spec: tests/setup-family-repo.bats -- use a complete typed old-base pull inventory for retargeting and readback.
open_pulls_on() {
  pull_rows=$(gh api --method GET --paginate "repos/$repo/pulls" -f state=open -f base="$1" -F per_page=100 --jq '
    if type != "array" then error("invalid pull request inventory") else .[] end |
    if (.number | type) == "number" and .state == "open" and (.base.ref | type) == "string"
      and (.base.repo.full_name | type) == "string"
    then [.number, .base.ref, .base.repo.full_name] | @tsv else error("invalid pull request row") end
  ') || return 1
  printf '%s\n' "$pull_rows" | LC_ALL=C awk -F '\t' -v branch="$1" -v repo="$repo" '
    $0=="" {next}
    NF!=3 || $1!~/^[1-9][0-9]*$/ || $2!=branch || tolower($3)!=tolower(repo) || seen[$1]++ {bad=1;next}
    {ids[++count]=$1}
    END {if(bad)exit 1; for(i=1;i<=count;i++)print ids[i]}
  '
}

# spec: tests/setup-family-repo.bats -- only a complete successful branch inventory can show that main is absent.
main_branch_state() {
  inventory=$(gh api --paginate "repos/$repo/branches?per_page=100" --jq '
    if type != "array" then error("invalid branch inventory") else
      (["page", (length | tostring)] | @tsv),
      (.[] | if (.name | type) == "string" and (.name | length) > 0
          and (.name | test("[\u0000-\u001f\u007f]") | not)
          and (.commit.sha | type) == "string"
        then ["branch", .name, .commit.sha] | @tsv else error("invalid branch row") end)
    end
  ') || return 1
  printf '%s\n' "$inventory" | LC_ALL=C awk -F '\t' '
    $1=="page" {
      if(NF!=2 || $2!~/^(0|[1-9][0-9]*)$/ || $2+0>100 || remaining)bad=1
      pages++;remaining=$2+0;next
    }
    $1=="branch" && NF==3 && pages && remaining>0 && $2!="" &&
     $2!~/[\001-\037\177\\]/ && $3~/^[0-9a-f]+$/ && (length($3)==40 || length($3)==64) {
      if(seen[$2]++)bad=1
      remaining--;next
    }
    {bad=1}
    END{if(bad || !pages || remaining)exit 1; print ("main" in seen)?"yes":"no"}
  '
}

settle() {
  main=$(main_branch_state) || die "could not observe $repo's complete branch inventory"
  if [ "$main" = yes ]; then
    old="$(gh api "repos/$repo" --jq .default_branch)" || die "could not read $repo's default branch"
    if [ "$old" != main ]; then
      git check-ref-format "refs/heads/$old" || die "could not validate $repo's old default branch"
      prs="$(open_pulls_on "$old")" || die "could not list all of $repo's open PRs on $old"
      n=0
      for p in $prs; do
        gh pr edit "$p" -R "$repo" --base main >/dev/null || die "could not move $repo#$p from $old to main"
        n=$((n + 1))
      done
      remaining="$(open_pulls_on "$old")" || die "could not verify PR retargeting on $old"
      [ -z "$remaining" ] || die "$old still has open PRs; leaving the default branch unchanged"
      echo "setup-family-repo: moved $n open PRs from $old to main; no open PRs remain on $old in the readback"
    fi
  fi
  {
    printf '{"visibility":"public","has_issues":true,"has_projects":true,"has_wiki":false,'
    printf '"allow_squash_merge":true,"allow_merge_commit":true,"allow_rebase_merge":true,'
    printf '"allow_auto_merge":true,"delete_branch_on_merge":false'
    [ "$main" = no ] || printf ',"default_branch":"main"'
    printf '}\n'
  } | gh api -X PATCH "repos/$repo" --input - >/dev/null || die "could not write $repo's settings"
  printf '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}\n' \
    | gh api -X PUT "repos/$repo/actions/permissions/workflow" --input - >/dev/null \
    || die "could not write $repo's Actions token permissions"
  echo "setup-family-repo: $repo is public, with the family's merge, auto-merge and Actions settings"

  if [ "$main" = no ]; then
    echo "setup-family-repo: $repo has no main yet: settle it again once main exists, to protect main"
  else
    checks="$(printf '%s\n' "$@")"
    if [ $# -eq 0 ]; then
      tree="$(mktemp -d "${TMPDIR:-/tmp}/settle.XXXXXX")" || die "could not make a temp dir to clone $repo into"
      gh repo clone "$repo" "$tree/clone" -- --depth 1 --branch main >/dev/null \
        || { rm -rf "$tree"; die "could not clone $repo's main"; }
      checks="$(sh "$SELF/required-checks.sh" "$tree/clone")" \
        || { rm -rf "$tree"; die "adopt the gate, or name the checks"; }
      rm -rf "$tree"
    fi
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
  # spec: tests/repo-topics-test.sh -- one received line is one topic, including any spaces that make it invalid.
  topics="$(gh api "repos/$repo/topics" --jq '
    .names | if type == "array" and all(.[]; type == "string" and length > 0 and (test("[\n\r]") | not))
    then .[] else error("invalid topic list") end
  ')" || die "could not read $repo's topics"
  if [ -n "$expected_topics" ];then
    observed_topics=$(printf '%s\n' "$topics" | LC_ALL=C sort) || die "could not compare $repo's topics"
    [ "$observed_topics" = "$expected_topics" ] || die "$repo's topics differ from the approved create plan"
  fi
  set --
  if [ -n "$topics" ]; then
    while IFS= read -r topic; do set -- "$@" "$topic"; done <<EOF
$topics
EOF
  fi
  if ! sh "$SELF/policy/remote.sh" topics-check "$name" "$@"; then
    echo "setup-family-repo: $repo's topics do not meet the family rule; fix them, then settle again:" >&2
    echo "  gh repo edit $repo --add-topic <topic> --remove-topic <topic>" >&2
    exit 1
  fi
}

case "$cmd" in
  create|create-plan)
    [ $# -ge 3 ] && [ -n "$1" ] || usage
    desc=$1
    planned=$(sh "$SELF/policy/rules/topics-create-plan.sh" "$name" "$@") || die "fix the topics and create intent; nothing was created"
    topic_payload=$(printf '%s\n' "$planned" | topics_json) || die "could not encode $repo's topic plan"
    if [ "$cmd" = create-plan ];then
      printf '%s\n' "$topic_payload"
      exit 0
    fi
    command -v gh >/dev/null 2>&1 || die "needs the gh CLI"
    expected_topics=$(printf '%s\n' "$planned" | LC_ALL=C sort) || die "could not prepare $repo's topic readback"
    if gh repo view "$repo" --json name >/dev/null 2>&1; then die "$repo already exists; settle it instead"; fi
    gh repo create "$repo" --public --description "$desc" --disable-wiki >/dev/null || die "could not create $repo"
    echo "setup-family-repo: created $repo (empty)"
    printf '%s\n' "$topic_payload" | gh api -X PUT "repos/$repo/topics" --input - >/dev/null \
      || die "could not write $repo's topics"
    echo "setup-family-repo: $repo's topics: $(printf '%s\n' "$planned" | paste -sd' ' -)"
    settle ;;
  settle)
    command -v gh >/dev/null 2>&1 || die "needs the gh CLI"
    settle "$@" ;;
  *) usage ;;
esac
