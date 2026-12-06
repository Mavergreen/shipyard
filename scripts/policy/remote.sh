#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-remote-test.sh -- pure remote policy; authenticated collection and mutation belong to Fleet.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
[ $# -ge 1 ] || exit 2
verb=$1;shift
# spec: tests/repo-topics-test.sh -- the native topic rules are shared by the read-only audit and setup readback.
if [ "$verb" = topics-check ];then exec sh "$SELF/../repo-topics.sh" check "$@";fi
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-remote.XXXXXX");trap 'rm -rf "$w"' EXIT
version=$(sh "$SELF/code-digest.sh") || exit 2
case "$verb" in
 bypass-report)sh "$SELF/bypass-report.sh" "$version" "$@";exit $?;;
 contributor-report)sh "$SELF/contributor-report.sh" "$version" "$@";exit $?;;
 bootstrap-report)sh "$SELF/bootstrap-report.sh" "$version" "$@";exit $?;;
 settle-report)sh "$SELF/settle-report.sh" "$version" "$@";exit $?;;
 create-eligibility)sh "$SELF/create-eligibility.sh" "$version" "$@";exit $?;;
 attention-report)exec sh "$SELF/attention-report.sh" "$version" "$@";;
 pull-check-report|pull-build-report)sh "$SELF/pull-check-report.sh" "$verb" "$version" "$@";exit $?;;
 lifecycle-plan)sh "$SELF/lifecycle-plan.sh" "$@";exit $?;;release-plan)
 [ $# = 2 ] && [ "$1" = --root ] || exit 2
 cat > "$w/context"
 sh "$SELF/../release-plan.sh" --root "$2" --context "$w/context" --out "$w/release-plan" || exit 2
 sh "$SELF/release-plan-format.sh" "$w/release-plan" || exit 2
 cat "$w/release-plan"
 exit 0;;check-coverage)sh "$SELF/check-coverage.sh" "$@";exit $?;;version)[ $# = 0 ] || exit 2;printf '%s\n' "$version";exit 0;;workflow-applicable)
 case "$#" in
  6);;
  8)[ "$7" = --base-ref ] && [ "$2" = pull_request ] || exit 2;;
  *)exit 2;;
 esac
 [ "$1" = --event ] && [ "$3" = --ref ] && [ "$5" = --default-ref ] || exit 2
 cat > "$w/workflow.yml"
 sh "$SELF/workflow/model.sh" read "$w/workflow.yml" --out "$w/model" || exit 2
 sh "$SELF/workflow/model.sh" applicable --model "$w/model" "$@"
 exit $?;;export)sh "$SELF/remote-export.sh" "$version" "$@";exit $?;;evaluate)[ $# = 0 ] || exit 2;;*)exit 2;;esac
cat > "$w/input"
tr -d '\000' < "$w/input" > "$w/clean"
cmp -s "$w/input" "$w/clean" || exit 2
awk -v version="$version" -f "$SELF/github-repository.awk" -f "$SELF/utc-timestamp.awk" -f "$SELF/remote-input.awk" "$w/input" || exit 2
printf 'schema\tshipyard-remote/v1\n' > "$w/report"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" {if($2=="kind")$3="evaluation";print}' "$w/input" >> "$w/report"
# spec: tests/policy-remote-test.sh -- A non-whitespace separator preserves empty fields. It cannot occur in a validated frame.
sep=$(printf '\037')
awk -F '\t' 'BEGIN{OFS=sprintf("%c",31)} $1=="desired" {print $2,$3,$4,$5,$6,$7}' "$w/input" > "$w/requirements"
pass=0;fail=0;blocked=0;not_applicable=0;intents=0
topics_value=;topics_read=no
while IFS="$sep" read -r rule subject cap desired scope revision;do
 REMOTE_RULE=$rule REMOTE_SUBJECT=$subject awk -F '\t' 'BEGIN{OFS=sprintf("%c",31)} $1=="observation" && $2==ENVIRON["REMOTE_RULE"] && $3==ENVIRON["REMOTE_SUBJECT"] {print $4,$5,$6,$7,$8}' "$w/input" > "$w/observation"
 status=cannot-read;value=;principal=;locator=;sampled=
 if [ -s "$w/observation" ];then IFS="$sep" read -r principal status value locator sampled < "$w/observation";fi
 verdict=blocked;remedy=collect-readable-observation;provider=;operation=
 measured=$status
 # spec: tests/policy-remote-contract-test.sh -- these checks validate evidence before reporting the profile exemption or protected secret names.
 case "$cap" in github-topics|github-organization-secret-shadowing)measured=observed;;esac
 if [ "$rule:$desired" = remote-audit:declared-contexts: ];then measured=observed;fi
 case "$measured" in
 observed|missing)
  case "$cap" in
   github-automerge)
    if [ "$desired" != true ] && [ "$desired" != false ];then remedy=unsupported-automerge-requirement
    elif [ "$locator" != "/repos/$subject" ];then remedy=automerge-needs-repository-observation;value=
    elif [ "$status" = observed ] && [ "$value" = "$desired" ];then verdict=pass;remedy=-
    elif [ "$status" = missing ] || [ "$value" = true ] || [ "$value" = false ];then verdict=fail;provider=api;operation=set-repository-automerge;remedy=$operation
    else remedy=malformed-automerge-observation;fi;;
   github-repository-visibility)
    if [ "$status" = observed ] && [ "$locator" = "/repos/$subject" ];then
     case "$value" in
      public)verdict=pass;remedy=-;;
      private|internal)verdict=fail;remedy=review-repository-visibility;;
      *)remedy=malformed-repository-visibility;;
     esac
    else remedy=repository-visibility-needs-evidence;fi;;
   github-organization-secret-shadowing)
    if [ "$status" != observed ] || [ "$locator" != "/repos/$subject/actions/secrets" ];then
     remedy=read-repository-secret-metadata;value=
    else
     printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/shadow.json" || exit 2
     rm -f "$w/shadow.model"
     if sh "$SELF/structured/read.sh" read-json "$w/shadow.json" --out "$w/shadow.model" 2> "$w/shadow.error" &&
      awk -f "$SELF/structured/validate.awk" "$w/shadow.model" 2> "$w/shadow.error" &&
      sh "$SELF/structured/bind-source.sh" "$w/shadow.model" "$w/shadow.json" json &&
      awk -F '\t' -v reserved="$desired" '
       BEGIN{split(reserved,names,",");for(i in names)allowed[names[i]]=1}
       $1=="list" && $2=="$" {root++;next}
       $1=="scalar" && $2~/^\$\/[0-9]+$/ && $3=="string" && $4 in allowed && !seen[$4]++ {count++;next}
       $1~/^(map|list|scalar)$/ {bad=1}
       END{if(root!=1 || bad)exit 2;print count+0}
      ' "$w/shadow.model" > "$w/shadow.count";then
      if [ "$(cat "$w/shadow.count")" = 0 ];then verdict=pass;remedy=-
      else verdict=fail;remedy=resolve-repository-secret-shadow;fi
     else remedy=malformed-repository-secret-metadata;value=;fi
    fi;;
   github-secret-eligibility)
    # spec: tests/policy-remote-test.sh -- Eligibility and runtime validity are distinct capabilities.
    if [ "$desired" != organization ];then remedy=unsupported-secret-scope
    elif [ "$status" = missing ];then
     if [ "$locator" = "/orgs/${subject%%/*}/actions/secrets" ];then verdict=fail;provider=interaction;operation=request-existing-signing-key;remedy=$operation
     else remedy=secret-eligibility-needs-scope-evidence;value=;fi
    elif [ "$locator" != "secret-metadata:$subject/SPARKLE_PRIVATE_KEY" ];then remedy=secret-eligibility-needs-scope-evidence;value=
    else
     printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/secret.json" || exit 2
     rm -f "$w/secret.model"
     if sh "$SELF/structured/read.sh" read-json "$w/secret.json" --out "$w/secret.model" 2> "$w/secret.error";then
      awk -f "$SELF/remote-secret.awk" "$w/secret.model" > "$w/secret.result" || exit 2
      tr '\011' '\037' < "$w/secret.result" > "$w/secret.verdict" || exit 2
      IFS="$sep" read -r verdict remedy secret_operation < "$w/secret.verdict"
      if [ "$secret_operation" != - ];then provider=api;operation=$secret_operation;fi
     else remedy=secret-eligibility-needs-scope-evidence;fi
    fi;;
   github-topics)
    name=${subject##*/}
    helper=$SELF/../repo-topics.sh
    scope_result=$(sh "$helper" scope "$name" 2> "$w/topics.error") || scope_result=blocked
    if [ "$scope_result" = exempt ];then
     verdict=not-applicable;remedy=organization-profile-repository
    elif [ "$scope_result" != required ];then remedy=topic-policy-helper-unavailable
    elif [ "$rule" = repository-topics-exemption ];then verdict=pass;value=$scope_result;remedy=-
    elif [ "$status" != observed ] || [ "$locator" != "/repos/$subject/topics" ];then remedy=topics-need-observation
    else
     if [ "$topics_value" != "$value" ] || [ "$topics_read" = no ];then
      topics_value=$value;topics_read=invalid
      printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/topics.json" || exit 2
      rm -f "$w/topics.model"
      # spec: tests/policy-remote-contract-test.sh -- repeat names invalidate the observed set even when their JSON spellings differ.
      if sh "$SELF/structured/read.sh" read-json "$w/topics.json" --out "$w/topics.model" 2> "$w/topics.error" &&
       awk -f "$SELF/structured/validate.awk" "$w/topics.model" 2> "$w/topics.error" &&
       sh "$SELF/structured/bind-source.sh" "$w/topics.model" "$w/topics.json" json &&
       awk -F '\t' '
        $1=="list" && $2=="$" {root++;next}
        $1=="scalar" && $2~/^\$\/[0-9]+$/ && $3=="string" {
         if(seen["@" $4]++)bad=1
         print $4
         next
        }
        $1~/^(map|list|scalar)$/ {bad=1}
        END{exit (root!=1 || bad)?2:0}
       ' "$w/topics.model" > "$w/topics";then
       topics_read=valid
      fi
     fi
     if [ "$topics_read" = valid ];then
      set --;while IFS= read -r topic;do set -- "$@" "$topic";done < "$w/topics"
      case "$rule" in
       repository-family-topics)set -- check-rule family "$name" "$@";;
       repository-kind-topic)set -- check-rule kind "$name" "$@";;
       repository-topic-validity)set -- check-rule validity "$name" "$@";;
       repository-subject-topics)set -- check-rule subjects "$name" "$@";;
       *)set -- check "$name" "$@";;
      esac
      topic_status=0
      sh "$helper" "$@" > "$w/topics.out" 2> "$w/topics.error" || topic_status=$?
      case "$topic_status" in
       0)verdict=pass;remedy=-
         case "$rule" in
          repository-subject-topics) if [ "$(cat "$w/topics.out")" = 0 ];then remedy=add-repository-subject-topic;fi;;
          github-topics) if grep -q 'warning: no subject topic' "$w/topics.error";then remedy=add-repository-subject-topic;fi;;
         esac;;
       1)
         if [ "$rule" = repository-subject-topics ];then verdict=not-applicable;remedy=subject-topics-need-valid-vocabulary
         else
          verdict=fail;remedy=repair-topic-vocabulary
          # spec: tests/policy-remote-contract-test.sh -- suggest only additions that preserve the exact current topic set.
          case "$rule" in
           github-topics) shift 2;;
           repository-family-topics) shift 3;;
          esac
          case "$rule" in
           github-topics|repository-family-topics)
            if missing=$(sh "$helper" missing-family "$name" "$@" 2> "$w/topics.error") && [ -n "$missing" ];then
             additions=$(printf '%s\n' "$missing" | paste -sd, -) || exit 2
             remedy=add-family-topics:$additions
            fi;;
          esac
         fi;;
       *)remedy=topic-policy-helper-unavailable;;
      esac
     else remedy=malformed-topics-observation;fi
    fi;;
   github-actions-policy)
    if [ "$desired" != read-no-approve ];then remedy=unsupported-actions-requirement
    elif [ "$status" != observed ];then remedy=actions-policy-needs-observation
    elif [ "$locator" != "/repos/$subject/actions/permissions/workflow" ];then remedy=actions-policy-needs-repository-observation;value=
    else
     case "$value" in
      read-no-approve)verdict=pass;remedy=-;;
      read-approve|write-no-approve|write-approve)verdict=fail;provider=api;operation=set-actions-policy;remedy=$operation;;
      *)remedy=malformed-actions-observation;;
     esac
    fi;;
   github-secret-runtime)remedy=runtime-proof-required;;
   github-required-checks)
    empty_revision=
    case "$rule:$desired" in
     github-required-checks:no-workflows-at-selected-revision)
      check_expected=;check_remedy=verify-empty-workflow-source;empty_revision=$revision;;
     settled-required:*) check_expected=;check_remedy=require-opted-in-ingredient-status;;
     remote-audit:*)
      check_expected=$w/check-expected
      printf '%s' "${desired#declared-contexts:}" | sh "$SELF/format.sh" decode > "$check_expected" || exit 2
      check_remedy=require-source-declared-main-checks;;
     *)check_expected=;check_remedy=trusted-check-producer-contract-required;;
    esac
    if [ "$check_remedy" = trusted-check-producer-contract-required ];then remedy=$check_remedy
    elif [ "$rule:$desired" = remote-audit:declared-contexts: ];then verdict=not-applicable;remedy=no-source-declared-required-contexts
    elif [ "$status" != observed ] || [ "$locator" != "required-check-metadata:$subject/main" ];then remedy=read-effective-main-check-metadata
    else
     printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/required.json" || exit 2
     rm -f "$w/required.model"
     if sh "$SELF/structured/read.sh" read-json "$w/required.json" --out "$w/required.model" 2> "$w/required.error" &&
      awk -f "$SELF/structured/validate.awk" "$w/required.model" 2> "$w/required.error" &&
      sh "$SELF/structured/bind-source.sh" "$w/required.model" "$w/required.json" json &&
      awk -v expected_file="$check_expected" -v empty_revision="$empty_revision" -f "$SELF/remote-required-status.awk" "$w/required.model" > "$w/required.result";then
      check_result=$(cat "$w/required.result")
      if [ -n "$empty_revision" ];then
       case "$check_result" in
        absent)verdict=not-applicable;remedy=no-workflow-source-or-configured-required-contexts;;
        present)remedy=provider-required-contexts-still-configured;;
        unbound)remedy=current-main-workflow-source-unverified;;
        *)exit 2;;
       esac
      elif [ "$check_result" = present ];then verdict=pass;remedy=-
      else verdict=fail;remedy=$check_remedy;fi
     else remedy=malformed-required-check-metadata;fi
    fi;;
   github-app-access)
    if [ "$desired" != mavergreen-pins-bot ];then remedy=unsupported-app-requirement
    elif [ "$status" = missing ];then
     if [ "$locator" = "/orgs/${subject%%/*}/installations" ];then verdict=fail;remedy=configure-existing-app-repository-access
     else remedy=app-access-needs-complete-installation-metadata;value=;fi
    else
     printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/app.json" || exit 2
     rm -f "$w/app.model"
     if sh "$SELF/structured/read.sh" read-json "$w/app.json" --out "$w/app.model" 2> "$w/app.error";then
      awk -v slug="$desired" -v locator="$locator" -v repository="$subject" -f "$SELF/remote-app.awk" "$w/app.model" > "$w/app.result" || exit 2
      tr '\011' '\037' < "$w/app.result" > "$w/app.verdict" || exit 2
      IFS="$sep" read -r verdict remedy app_operation < "$w/app.verdict"
      if [ "$app_operation" != - ];then provider=api;operation=$app_operation;fi
     else remedy=malformed-app-access-observation;fi
    fi;;
   github-package-access)remedy=capability-adapter-required;;
  esac;;
 esac
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$rule" "$verdict" "$subject" "$value" "$remedy" >> "$w/report"
 case "$verdict" in pass)pass=$((pass+1));;fail)fail=$((fail+1));;blocked)blocked=$((blocked+1));;not-applicable)not_applicable=$((not_applicable+1));;esac
 if [ -n "$operation" ];then
  # spec: tests/policy-remote-test.sh -- Reobservation changes sampling time without changing the resource facts.
  # spec: tests/policy-remote-test.sh -- Bind rule/subject/principal/status/value/locator; freshness is checked separately.
  REMOTE_RULE=$rule REMOTE_SUBJECT=$subject awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation" && $2==ENVIRON["REMOTE_RULE"] && $3==ENVIRON["REMOTE_SUBJECT"] {print $1,$2,$3,$4,$5,$6,$7}' "$w/input" > "$w/observation.identity" || exit 2
  shasum -a 256 < "$w/observation.identity" > "$w/hash";read -r observed rest < "$w/hash"
  printf 'intent\t%s\t%s\t%s\t%s\t%s\t%s\tpolicy\n' "$rule" "$subject" "$provider" "$operation" "$desired" "$observed" >> "$w/report"
  intents=$((intents+1))
 fi
done < "$w/requirements"
complete=true;rc=0
[ "$fail" = 0 ] || rc=1
if [ "$blocked" != 0 ];then complete=false;rc=2;fi
printf 'summary\t%s\t%s\t%s\t%s\t0\t%s\t%s\n' "$complete" "$pass" "$fail" "$blocked" "$not_applicable" "$intents" >> "$w/report"
count=$(awk 'END{print NR-1}' "$w/report")
printf 'end\t%s\n' "$count" >> "$w/report"
cat "$w/report"
exit "$rc"
