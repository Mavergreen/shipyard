#!/bin/sh
# platform: host-agnostic
#   usage: setup-family-repo.sh create NAME DESCRIPTION KIND SUBJECT...
#          setup-family-repo.sh settle|settle-review NAME [CHECK...]
#          setup-family-repo.sh create-plan NAME DESCRIPTION KIND SUBJECT...
#          setup-family-repo.sh create-review NAME DESCRIPTION KIND SUBJECT...
#          setup-family-repo.sh create-reviewed PROPOSAL_SHA256 NAME DESCRIPTION KIND SUBJECT...
#          create makes Mavergreen/NAME, empty and public, with the family topics, the kind topic KIND
#          and each SUBJECT topic (repo-topics.sh check refuses them, and nothing is created, unless
#          they meet the rule), then settles it. settle writes the family's
#          repo settings, idempotently: public; issues and projects on, wiki off; every merge method and
#          auto-merge allowed; Actions' token read-only and unable to approve pull requests; once main
#          exists, main as the default branch, after moving the open PRs based on the old default to
#          main (deleting a PR's base closes it, and Renovate then ignores that update), and its branch
#          protection. The protection requires each CHECK, or else what required-checks.sh prints for
#          the observed main revision: the conventions job and each PR workflow's required gate.
#          Settle verifies the written settings and protects the old PR base from automatic deletion.
#          Prints what GitHub's API cannot set. Last, settle reads the repo's
#          topics and exits 1, naming the fix, when repo-topics.sh check refuses them. Needs gh with
#          admin on the repo.
# spec: SKILL.md "Creating a family repo"
set -eu
org=Mavergreen
SELF="$(cd "$(dirname "$0")" && pwd)"
die() { echo "setup-family-repo: $*" >&2; exit 1; }
usage() {
  echo "usage: setup-family-repo.sh create|create-plan|create-review NAME DESCRIPTION KIND SUBJECT... | create-reviewed PROPOSAL_SHA256 NAME DESCRIPTION KIND SUBJECT... | settle|settle-review NAME [CHECK...]" >&2
  exit 2
}
[ $# -ge 2 ] || usage
cmd=$1;shift
reviewed=
if [ "$cmd" = create-reviewed ];then
  reviewed=$1;shift
  [ "${#reviewed}" = 64 ] || usage
  case "$reviewed" in *[!a-f0-9]*)usage;;esac
fi
[ $# -ge 1 ] || usage
name=$1;shift
case "$name" in ''|*/*|.*) die "'$name' is not a repo name" ;; esac
repo="$org/$name"

expected_topics=
topics_json() {
  LC_ALL=C awk 'BEGIN{printf "{\"names\":["} {if(NR>1)printf ",";printf "\"%s\"",$0} END{print "]}"}'
}

json_string() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

# spec: tests/repo-topics-test.sh -- creation review and live setup render the same initial settings.
repository_settings() {
  printf '{"visibility":"public","has_issues":true,"has_projects":true,"has_wiki":false,'
  printf '"allow_squash_merge":true,"allow_merge_commit":true,"allow_rebase_merge":true,'
  printf '"allow_auto_merge":true,"delete_branch_on_merge":false'
  [ "$1" != yes ] || printf ',"default_branch":"main"'
  printf '}\n'
}
workflow_settings() {
  printf '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}\n'
}
hash_stdin() {
  sum=$(shasum -a 256) || return 2
  printf '%s\n' "${sum%% *}"
}
report_identity() {
  encoded=$(printf '%s' "$2" | sh "$SELF/policy/format.sh" encode) || return 2
  printf 'identity\t%s\t%s\n' "$1" "$encoded"
}
create_review() {
  source_sha=$(hash_stdin < "$SELF/setup-family-repo.sh") || return 2
  printf 'schema\tshipyard-policy/v1\n'
  report_identity scope repository-creation-review || return 2
  report_identity execution-authority none || return 2
  report_identity repository "$repo" || return 2
  report_identity description "$desc" || return 2
  report_identity initial-history empty || return 2
  report_identity topics "$topic_payload" || return 2
  report_identity repository-settings "$(repository_settings no)" || return 2
  report_identity actions-settings "$(workflow_settings)" || return 2
  report_identity setup-sha256 "$source_sha"
}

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
    NF!=3 || $1!~/^[1-9][0-9]*$/ || ("ref:" $2)!=("ref:" branch) || tolower($3)!=tolower(repo) || seen[$1]++ {bad=1;next}
    {ids[++count]=$1}
    END {if(bad)exit 1; for(i=1;i<=count;i++)print ids[i]}
  '
}

# spec: tests/setup-family-repo.bats -- only a complete successful branch inventory can show that main is absent.
branch_inventory() {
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
      if($2 in revision)bad=1
      revision[$2]=$3
      remaining--;next
    }
    {bad=1}
    END{
      if(bad || !pages || remaining)exit 1
      for(branch in revision)print branch "\t" revision[branch]
    }
  '
}

branch_revision() {
  printf '%s\n' "$1" | LC_ALL=C awk -F '\t' -v branch="$2" '("ref:" $1)==("ref:" branch) {print $2}'
}

# spec: tests/setup-family-repo.bats -- resolve required gates before retargeting or changing settings.
settle_checks() {
  if [ "$#" -gt 0 ]; then
    for check do
      [ -n "$check" ] && [ "$check" = "$(printf '%s' "$check" | LC_ALL=C tr -d '[:cntrl:]')" ] ||
        die "invalid or empty required check name"
    done
    printf '%s\n' "$@"
  else
    tree="$(mktemp -d "${TMPDIR:-/tmp}/settle.XXXXXX")" || die "could not make a temp dir to clone $repo into"
    gh repo clone "$repo" "$tree/clone" -- --depth 1 --branch main >/dev/null \
      || { rm -rf "$tree"; die "could not clone $repo's main"; }
    cloned_revision="$(git -C "$tree/clone" rev-parse --verify HEAD)" \
      || { rm -rf "$tree"; die "could not identify the checked-out main revision"; }
    [ "$cloned_revision" = "$main_revision" ] \
      || { rm -rf "$tree"; die "main changed before required checks could be derived; settle again"; }
    derived="$(sh "$SELF/required-checks.sh" "$tree/clone")" \
      || { rm -rf "$tree"; die "adopt the gate, or name the checks"; }
    rm -rf "$tree"
    printf '%s\n' "$derived"
  fi
}

# spec: tests/setup-family-repo.bats -- a write response cannot stand in for fresh typed provider state.
verify_settings() {
  configured_branch="$(gh api "repos/$repo" --jq '
    if .visibility == "public" and .has_issues == true and .has_projects == true and .has_wiki == false
      and .allow_squash_merge == true and .allow_merge_commit == true and .allow_rebase_merge == true
      and .allow_auto_merge == true and .delete_branch_on_merge == false and (.default_branch | type) == "string"
    then .default_branch else error("repository settings differ from the requested values") end
  ')" || die "could not read back $repo's repository settings"
  [ "$main" = no ] || [ "$configured_branch" = main ] ||
    die "could not read back main as $repo's default branch"
  permissions="$(gh api "repos/$repo/actions/permissions/workflow" --jq '
    if .default_workflow_permissions == "read" and .can_approve_pull_request_reviews == false
    then "read-no-approve" else error("workflow token settings differ from the requested values") end
  ')" || die "could not read back $repo's Actions token permissions"
  [ "$permissions" = read-no-approve ] || die "invalid readback of $repo's Actions token permissions"
}

settle_protection() {
  ctx="$(printf '%s\n' "$checks" | while IFS= read -r c; do json_string "$c"; echo; done | paste -sd, -)"
  printf '{"required_status_checks":{"strict":false,"contexts":[%s]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null,"allow_force_pushes":false,"allow_deletions":false}\n' "$ctx" \
    | gh api -X PUT "repos/$repo/branches/main/protection" --input - >/dev/null \
    || die "could not protect $repo's main"
}
verify_protection() {
  observed="$(gh api "repos/$repo/branches/main/protection" --jq '
    def valid_label: type == "string" and length > 0 and (test("[\u0000-\u001f\u007f]") | not);
    if .enforce_admins.enabled == false and .allow_force_pushes.enabled == false and .allow_deletions.enabled == false
      and .required_pull_request_reviews == null and .restrictions == null and .required_status_checks.strict == false
    then .required_status_checks |
      if (.contexts | type) == "array" and all(.contexts[]; valid_label)
        and ((.checks == null) or ((.checks | type) == "array" and all(.checks[]; .context | valid_label)))
      then (.contexts + [(.checks // [])[] | .context]) | unique | .[]
      else error("invalid protected check list") end
    else error("branch protection differs from the requested values") end
  ')" || die "could not read back main's protection"
  expected="$(printf '%s\n' "$checks" | LC_ALL=C sort)"
  observed="$(printf '%s\n' "$observed" | LC_ALL=C sort)"
  [ "$observed" = "$expected" ] || die "main's protection requires different checks than requested"
}

prepare_settlement() {
  inventory="$(branch_inventory)" || die "could not observe $repo's complete branch inventory"
  main_revision="$(branch_revision "$inventory" main)"
  main=no
  old=
  checks=
  prs=
  if [ -n "$main_revision" ]; then
    main=yes
    checks="$(settle_checks "$@")" || exit 1
    if [ -n "$checks" ]; then
      printf '%s\n' "$checks" | LC_ALL=C awk '$0=="" || /[\001-\037\177]/ || seen[$0]++ {bad=1} END{exit bad+0}' ||
        die "invalid or duplicate required check name"
    fi
    old="$(gh api "repos/$repo" --jq .default_branch)" || die "could not read $repo's default branch"
    if [ "$old" != main ]; then
      git check-ref-format "refs/heads/$old" || die "could not validate $repo's old default branch"
      [ -n "$(branch_revision "$inventory" "$old")" ] || die "could not observe $repo's old default branch"
      prs="$(open_pulls_on "$old")" || die "could not list all of $repo's open PRs on $old"
    fi
  fi
}
# spec: tests/setup-family-repo.bats -- report the same planned settings and exact observed PR targets without applying them.
settlement_repository_id() {
  metadata=$(gh api "repos/$repo" --jq '[.id, .full_name] | @tsv') || return 2
  printf '%s\n' "$metadata" | LC_ALL=C awk -F '\t' -v repo="$repo" '
    NR==1 && NF==2 && $1~/^[1-9][0-9]*$/ && tolower($2)==tolower(repo) {id=$1}
    END{if(NR!=1 || id=="")exit 2;print id}
  '
}
settle_review() {
  repository_id=$(settlement_repository_id) || die "could not bind $repo's identity for settlement review"
  prepare_settlement "$@"
  current_inventory=$(branch_inventory) || die "could not resample $repo's complete branch inventory"
  [ "$(branch_revision "$current_inventory" main)" = "$main_revision" ] || die "main changed during settlement review"
  retain=no
  old_revision=
  if [ -n "$old" ];then
    current_default=$(gh api "repos/$repo" --jq .default_branch) || die "could not resample $repo's default branch"
    [ "$current_default" = "$old" ] || die "default branch changed during settlement review"
    if [ "$old" != main ];then
      old_revision=$(branch_revision "$inventory" "$old")
      [ "$(branch_revision "$current_inventory" "$old")" = "$old_revision" ] ||
        die "previous default branch changed during settlement review"
      current_pulls=$(open_pulls_on "$old") || die "could not resample $repo's old-base pull requests"
      [ "$(printf '%s\n' "$current_pulls" | LC_ALL=C sort)" = "$(printf '%s\n' "$prs" | LC_ALL=C sort)" ] ||
        die "old-base pull requests changed during settlement review"
      retain=yes
    fi
  fi
  [ "$(settlement_repository_id)" = "$repository_id" ] || die "repository identity changed during settlement review"
  printf 'schema\tshipyard-policy/v1\n'
  report_identity scope repository-settlement-review
  report_identity execution-authority none
  report_identity repository "$repo"
  report_identity repository-id "$repository_id"
  report_identity main-revision "${main_revision:--}"
  report_identity previous-default "${old:--}"
  report_identity previous-default-revision "${old_revision:--}"
  report_identity retain-previous-default "$retain"
  report_identity retarget-pulls "${prs:--}"
  report_identity required-checks "${checks:--}"
  report_identity repository-settings "$(repository_settings "$main")"
  report_identity actions-settings "$(workflow_settings)"
  printf 'end\t12\n'
}

settle() {
  prepare_settlement "$@"
  if [ "$main" = yes ];then
    if [ "$old" != main ]; then
      n=0
      for p in $prs; do
        gh pr edit "$p" -R "$repo" --base main >/dev/null || die "could not move $repo#$p from $old to main"
        n=$((n + 1))
      done
      remaining="$(open_pulls_on "$old")" || die "could not verify PR retargeting on $old"
      [ -z "$remaining" ] || die "$old still has open PRs; leaving the default branch unchanged"
      echo "setup-family-repo: moved $n open PRs from $old to main; no open PRs remain on $old in the readback"
    fi
    if [ -n "$checks" ]; then
      settle_protection
      verify_protection
    fi
  fi
  repository_settings "$main" | gh api -X PATCH "repos/$repo" --input - >/dev/null || die "could not write $repo's settings"
  workflow_settings \
    | gh api -X PUT "repos/$repo/actions/permissions/workflow" --input - >/dev/null \
    || die "could not write $repo's Actions token permissions"
  verify_settings
  if [ "$main" = yes ] && [ -n "$checks" ]; then verify_protection; fi
  afterward="$(branch_inventory)" || die "could not read back $repo's complete branch inventory"
  [ "$(branch_revision "$afterward" main)" = "$main_revision" ] || die "main changed during settlement; settle again"
  if [ "$main" = no ]; then
    echo "setup-family-repo: $repo has no main yet: settle it again once main exists, to protect main"
  else
    if [ "$old" != main ]; then
      [ -n "$(branch_revision "$afterward" "$old")" ] || die "bootstrap branch $old disappeared during settlement"
      remaining="$(open_pulls_on "$old")" || die "could not read back open PRs on $old"
      [ -z "$remaining" ] || die "$old gained open PRs during settlement; settle again before deleting it"
    fi
    if [ -z "$checks" ]; then
      echo "setup-family-repo: main is NOT protected: $repo's main has no conventions job or PR workflow" \
        "to read checks from (or name the checks)"
    else
      echo "setup-family-repo: main requires: $(printf '%s\n' "$checks" | paste -sd';' - | sed 's/;/; /g')"
    fi
  fi
  echo "setup-family-repo: $repo is public, with the family's merge, auto-merge and Actions settings"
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
  create|create-plan|create-review|create-reviewed)
    [ $# -ge 3 ] && [ -n "$1" ] || usage
    desc=$1
    planned=$(sh "$SELF/policy/rules/topics-create-plan.sh" "$name" "$@") || die "fix the topics and create intent; nothing was created"
    topic_payload=$(printf '%s\n' "$planned" | topics_json) || die "could not encode $repo's topic plan"
    if [ "$cmd" = create-plan ];then
      printf '%s\n' "$topic_payload"
      exit 0
    fi
    case "$cmd" in
      create-review|create-reviewed)
        proposal=$(create_review) || die "could not prepare the create review"
        digest=$(printf '%s\n' "$proposal" | hash_stdin) || die "could not bind the create review"
        if [ "$cmd" = create-review ];then
          printf '%s\n' "$proposal"
          report_identity proposal-sha256 "$digest"
          printf 'end\t10\n'
          exit 0
        fi
        [ "$digest" = "$reviewed" ] || die "create proposal differs from the reviewed digest"
        ;;
    esac
    command -v gh >/dev/null 2>&1 || die "needs the gh CLI"
    expected_topics=$(printf '%s\n' "$planned" | LC_ALL=C sort) || die "could not prepare $repo's topic readback"
    if gh repo view "$repo" --json name >/dev/null 2>&1; then die "$repo already exists; settle it instead"; fi
    gh repo create "$repo" --public --description "$desc" --disable-wiki >/dev/null || die "could not create $repo"
    echo "setup-family-repo: created $repo (empty)"
    printf '%s\n' "$topic_payload" | gh api -X PUT "repos/$repo/topics" --input - >/dev/null \
      || die "could not write $repo's topics"
    echo "setup-family-repo: $repo's topics: $(printf '%s\n' "$planned" | paste -sd' ' -)"
    settle ;;
  settle|settle-review)
    command -v gh >/dev/null 2>&1 || die "needs the gh CLI"
    if [ "$cmd" = settle-review ];then settle_review "$@";else settle "$@";fi ;;
  *) usage ;;
esac
