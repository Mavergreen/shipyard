#!/bin/sh
# platform: host-agnostic
#   usage: audit-repo-settings.sh [org]        (default: Mavergreen)
#          Prints a verdict line and exits non-zero when anything is off (a private repo, which on the
#          org's free plan gets no org secrets; topics that repo-topics.sh check refuses; auto-merge
#          off; main without a required check, or without its release.yml's Mavergreen/mavericks-vm
#          job among them). An unreadable classic-protection response also exits non-zero.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "These two
#       settings are the only conventions the gate cannot check -- audit them" -- "Allow auto-merge"
#       (OFF by GitHub default) and branch protection on main requiring the PR build check are GitHub
#       repo state, reachable only through the API, so no renovate.json preset can set them; they
#       drifted exactly that way (four repos created 2026-08-02..08-04 had neither, and
#       signal-desktop's Signal 8.26.0 sat green and unmerged for a MONTH with nothing going red).
#       Not a CI gate: reading branch protection requires ADMIN, which a workflow's default
#       GITHUB_TOKEN does not have, so this runs with a human's `gh` credentials instead.
set -eu
org="${1:-Mavergreen}"
SELF="$(cd "$(dirname "$0")" && pwd)"
command -v gh >/dev/null 2>&1 || { echo "audit-repo-settings: needs the gh CLI" >&2; exit 1; }

case "$org" in ''|*[!a-zA-Z0-9-]*) echo "audit-repo-settings: invalid organization name" >&2; exit 2;; esac
# spec: tests/repo-topics-test.sh -- collect all pages once and reject a partial listing before issuing any verdict.
repos="$(gh api --paginate "orgs/$org/repos?type=all&per_page=100" --jq '
  .[] | if (.name | type == "string" and test("^[A-Za-z0-9_.-]+$"))
    and (.topics | type == "array" and all(.[]; type == "string" and test("^[a-z0-9-]+$")))
  then ([.name] + .topics) | join(" ") else error("invalid repository topic metadata") end
')" || { echo "audit-repo-settings: could not list $org's repos and topics" >&2; exit 1; }
[ -n "$repos" ] || { echo "audit-repo-settings: no repositories visible in $org" >&2; exit 1; }
w=$(mktemp -d "${TMPDIR:-/tmp}/audit-repo-settings.XXXXXX");trap 'rm -rf "$w"' EXIT
printf '%s\n' "$repos" > "$w/repositories"
# spec: tests/repo-topics-test.sh -- verify the full literal repository identity and reject repeated names before reading individual settings.
LC_ALL=C awk -v org="$org" -f "$SELF/policy/github-repository.awk" -f - "$w/repositories" >&2 <<'AWK' || exit 1
  !github_repository_valid(org "/" $1) {
    print "audit-repo-settings: invalid repository name in the " org " inventory"
    exit 1
  }
  seen["@" tolower($1)]++ {
    print "audit-repo-settings: repeated repository name in the " org " inventory"
    exit 1
  }
AWK
repos="$(LC_ALL=C sort "$w/repositories")"
read_repository_settings() {
  # spec: tests/repo-topics-test.sh -- compare typed settings from one exact repository response.
  rm -f "$w/settings-model" &&
    gh api "repos/$org/$repo" > "$w/settings.json" &&
    sh "$SELF/policy/structured/read.sh" read-json "$w/settings.json" --out "$w/settings-model" &&
    LC_ALL=C awk -F '\t' -v repository="$org/$repo" '
      BEGIN {visibility="?";automerge="?"}
      $1=="map" && $2=="$" {root++}
      $1=="scalar" && $2=="$/full_name" && $3=="string" && tolower($4)==tolower(repository) {identity++}
      $1=="scalar" && $2=="$/visibility" && $3=="string" && $4~/^(public|private|internal)$/ {visibility=$4}
      $1=="scalar" && $2=="$/allow_auto_merge" && $3=="boolean" {automerge=$4}
      END {if(root!=1 || identity!=1)exit 2;print visibility,automerge}
    ' "$w/settings-model"
}
decode_context() { printf '%s' "$1" | sh "$SELF/policy/format.sh" decode; }
read_required_contexts() {
  # spec: tests/repo-topics-test.sh -- preserve context identities as typed string records until display.
  rm -f "$w/context-model" &&
    gh api "repos/$org/$repo/branches/main/protection" \
      --jq '.required_status_checks.contexts | @json' > "$w/context.json" &&
    sh "$SELF/policy/structured/read.sh" read-json "$w/context.json" --out "$w/context-model" &&
    LC_ALL=C awk -F '\t' '
      $2=="$" && $1=="list" {list++}
      $2~/^\$\/[0-9]+$/ {
        if($1!="scalar" || $3!="string" || $4=="" || $4~/%(09|0A|0D)|[\177]/)bad=1
        else print $4
      }
      END {if(list!=1 || bad)exit 2}
    ' "$w/context-model" > "$w/contexts"
}
display_required_contexts() {
  separator=
  while IFS= read -r encoded;do
    name=$(decode_context "$encoded") || return 2
    printf '%s%s' "$separator" "$name"
    separator=,
  done < "$w/contexts"
}
read_main_revision() {
  # spec: tests/repo-topics-test.sh -- compare protection and VM jobs from one observed main revision.
  revision=$(gh api "repos/$org/$repo/git/ref/heads/main" --jq '
    if .ref=="refs/heads/main" and .object.type=="commit" and (.object.sha | type=="string")
    then .object.sha else error("invalid main ref") end
  ') || return 2
  [ "${#revision}" = 40 ] || return 2
  case "$revision" in *[!0123456789abcdef]*)return 2;;esac
  printf '%s\n' "$revision"
}
vm_check_names() {
  read_workflow() {
    rm -f "$w/$2"
    gh api -H 'Accept: application/vnd.github.raw' "repos/$org/$repo/contents/$1?ref=$main_revision" > "$w/$2.yml" 2>/dev/null &&
      [ -s "$w/$2.yml" ] &&
      sh "$SELF/policy/workflow/legacy-target-dependencies.sh" --vm-check-names "$w/$2.yml" > "$w/$2"
  }
  read_workflow .github/workflows/release.yml caller || return 2
  tab=$(printf '\t')
  while IFS="$tab" read -r role encoded target;do
    if [ "$role" = vm ];then
      printf '%s\n' "$encoded"
    else
      read_workflow "$target" callee || return 2
      while IFS="$tab" read -r callee_role callee_encoded callee_target;do
        [ "$callee_role" = vm ] || continue
        printf '%s / %s\n' "$encoded" "$callee_encoded"
      done < "$w/callee"
    fi
  done < "$w/caller"
}
bad=0
settings_unavailable=0
protection_unavailable=0
source_unavailable=0
printf '%-28s %-10s %-10s %s\n' REPO VISIBILITY AUTO-MERGE 'REQUIRED CHECKS ON main'
while read -r repo topics <&3; do
  topic_status=0
  why="$(sh "$SELF/policy/remote.sh" topics-check "$repo" $topics 2>&1 >/dev/null)" || topic_status=$?
  [ "$topic_status" = 0 ] || bad=$((bad + 1))
  if [ -n "$why" ]; then
    printf '%s\n' "$why" | sed "s/^repo-topics: $repo: /-> topics: /" | while IFS= read -r l; do
      printf '%-28s %s\n' "$repo" "$l"
    done
  fi

  if ! settings=$(read_repository_settings 2>/dev/null);then
    printf '%-28s %-10s %-10s %s\n' "$repo" '?' '?' '(repository settings unavailable)'
    settings_unavailable=$((settings_unavailable + 1))
    continue
  fi
  vis=${settings% *};am=${settings#* }
  case "$vis" in
    public) ;;
    '?') settings_unavailable=$((settings_unavailable + 1));;
    *) bad=$((bad + 1));;
  esac

  # spec: tests/repo-topics-test.sh -- workflow absence is a verdict only after all pages match the advertised total.
  inventory_status=0
  workflow_recs="$(gh api --paginate "repos/$org/$repo/actions/workflows?per_page=100" --jq '
    if (.total_count | type) == "number" and (.workflows | type) == "array"
    then "total \(.total_count)", (.workflows[] |
      if (.id | type) == "number" and (.path | type) == "string" and (.state | type) == "string"
      then "workflow \(.id) \(.path | @uri) \(.state)" else error("invalid workflow row") end)
    else error("invalid workflow inventory") end
  ' 2>/dev/null)" || inventory_status=$?
  if [ "$inventory_status" = 0 ]; then
    workflow_state="$(printf '%s\n' "$workflow_recs" | LC_ALL=C awk '
      $1=="total" && NF==2 && $2~/^(0|[1-9][0-9]*)$/ {
        if(totals && expected!=$2)bad=1
        expected=$2;totals++;next
      }
      $1=="workflow" && NF==4 && $2~/^[1-9][0-9]*$/ && $3~/^[A-Za-z0-9._%~-]+$/ &&
          $4~/^[a-z_]+$/ && !ids[$2]++ && !paths[$3]++ {
        count++
        if($3==".github%2Fworkflows%2Frelease.yml")state=$4
        next
      }
      {bad=1}
      END {
        if(!totals || count+0!=expected+0 || bad)exit 2
        if(state!="")print state
      }
    ')" || inventory_status=$?
  fi
  if [ "$inventory_status" != 0 ]; then
    printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" '(workflow inventory unavailable)'
    bad=$((bad + 1))
    continue
  fi
  case "$workflow_state" in
    '') printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" '(no release.yml in the complete workflow inventory)'; continue ;;
    active) ;;
    *) printf '%-28s %-10s %-10s release.yml is %s\n' "$repo" "$vis" "$am" "$workflow_state"; bad=$((bad + 1)); continue ;;
  esac

  case "$am" in
    true) ;;
    '?') settings_unavailable=$((settings_unavailable + 1));;
    false) bad=$((bad + 1));;
  esac
  if ! main_revision=$(read_main_revision 2>/dev/null);then
    printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" '(main revision unavailable)'
    source_unavailable=$((source_unavailable + 1))
    continue
  fi
  # spec: tests/repo-topics-test.sh -- a failed response cannot establish which checks are required.
  if ! read_required_contexts 2>/dev/null || ! check_display=$(display_required_contexts); then
    printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" '(classic branch protection unavailable)'
    protection_unavailable=$((protection_unavailable + 1))
    continue
  fi
  # spec: SKILL.md "Acceptance on real 10.9" -- main requires the release.yml job that runs
  #       Mavergreen/mavericks-vm, by its check name: its name: if set, else its job id; for a job
  #       calling a local reusable workflow, "<caller> / <called job>", as GitHub names it.
  if ! vmjobs=$(vm_check_names);then
    printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" "(cannot read release.yml's jobs or one of its local reusable workflows)"
    source_unavailable=$((source_unavailable + 1))
    continue
  fi
  if ! readback=$(read_main_revision 2>/dev/null) || [ "$readback" != "$main_revision" ];then
    printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" '(main revision changed or became unavailable)'
    source_unavailable=$((source_unavailable + 1))
    continue
  fi
  if [ ! -s "$w/contexts" ]; then
    check_display='NONE (protected, but no required check)'
    bad=$((bad + 1))
  fi
  printf '%-28s %-10s %-10s %s\n' "$repo" "$vis" "$am" "$check_display"
  [ -n "$vmjobs" ] || continue
  while IFS= read -r vj; do
    grep -Fqx -e "$vj" "$w/contexts" && continue
    [ "$?" -eq 1 ] || exit 1
    vm_name=$(decode_context "$vj") || exit 1
    printf '%-28s %s\n' '' "-> main does not require $vm_name, its 10.9 acceptance job"
    bad=$((bad + 1))
  done <<EOF
$vmjobs
EOF
done 3<<EOF
$repos
EOF

echo
if [ "$bad" -eq 0 ] && [ "$settings_unavailable" -eq 0 ] && [ "$protection_unavailable" -eq 0 ] && [ "$source_unavailable" -eq 0 ]; then
  echo "audit-repo-settings: ok — every repo is public with the family's topics; observed release workflows have auto-merge and classic required checks"
  exit 0
fi
if [ "$settings_unavailable" -ne 0 ]; then
  echo "audit-repo-settings: repository settings unavailable for $settings_unavailable required observation(s)" >&2
fi
if [ "$protection_unavailable" -ne 0 ]; then
  echo "audit-repo-settings: classic branch protection unavailable for $protection_unavailable active release workflow(s)" >&2
fi
if [ "$source_unavailable" -ne 0 ]; then
  echo "audit-repo-settings: main workflow source unavailable for $source_unavailable active release workflow(s)" >&2
fi
[ "$bad" -ne 0 ] || exit 1
echo "audit-repo-settings: $bad setting(s) keep org secrets from a private repo, miss the family's topics, would stop a green Renovate bump from merging, or let a PR merge without its 10.9 acceptance job" >&2
echo "    fix: sh scripts/setup-family-repo.sh settle <repo>   (writes every family repo setting, idempotently)" >&2
echo "    or by hand: gh api -X PATCH repos/$org/<repo> -F allow_auto_merge=true" >&2
echo "    topics: gh repo edit $org/<repo> --add-topic <topic>   (sh scripts/repo-topics.sh family | kinds)" >&2
echo "    fix: printf '{\"required_status_checks\":{\"strict\":false,\"contexts\":[\"<job>\"]},\"enforce_admins\":false,\"required_pull_request_reviews\":null,\"restrictions\":null}' | gh api -X PUT repos/$org/<repo>/branches/main/protection --input -" >&2
echo "    the context is the build JOB NAME; read it from a real run first:" >&2
echo "    gh api repos/$org/<repo>/commits/main/check-runs --jq '[.check_runs[].name]|unique'" >&2
exit 1
