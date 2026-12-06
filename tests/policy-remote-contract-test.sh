#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.tsv scripts/policy/remote.sh -- the canonical remote leaf is advertised only with its source-bound export and real native verdict.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/remote-contract.XXXXXX")
trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: $1";bad=1; }
if ! awk -F '\t' '$1=="automerge-enabled" && $2=="remote" && $4=="remote.sh" && $8=="implemented" {ok=1} END{exit !ok}' "$scripts/policy/registry.tsv";then
 fail 'automerge-enabled is not registered as an implemented remote predicate'
fi
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows"
printf 'on:\n  push:\n    branches: [main]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo test\n' > "$r/.github/workflows/ci.yml"
git -C "$r" add .
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
sh "$scripts/policy/remote.sh" export --root "$r" --repo Mavergreen/demo --revision HEAD > "$w/desired"
if ! awk -F '\t' '$1=="desired" && $2=="automerge-enabled" && $3=="Mavergreen/demo" && $4=="github-automerge" && $5=="true" {n++} $1=="desired" && $2=="github-automerge" {bad=1} END{exit !(n==1 && !bad)}' "$w/desired";then
 fail 'native export does not bind the canonical registry rule to its existing capability'
fi
revision=$(awk -F '\t' '$1=="identity" && $2=="source-revision" {print $3}' "$w/desired")
# spec: scripts/policy/remote-input.awk -- a correct subject cannot overwrite a different subject for the same rule.
for rule in repo-public org-secret-only github-required-checks remote-audit settled-required;do
 cap=github-required-checks
 locator='required-check-metadata:%s/main'
 case "$rule" in
  repo-public)cap=github-repository-visibility;expected=public;locator='/repos/%s';;
  org-secret-only)cap=github-organization-secret-shadowing;expected=MAVERICKS_VM_KEY,PINS_BOT_PRIVATE_KEY,SPARKLE_PRIVATE_KEY;locator='/repos/%s/actions/secrets';;
  github-required-checks)expected=no-workflows-at-selected-revision;;
  remote-audit)expected=declared-contexts:;;
  settled-required)expected=ingredients-settled;;
 esac
 {
  awk -F '\t' 'BEGIN{OFS=FS} $1=="schema"{print} $1=="identity"{if($2=="kind")$3="observations";print}' "$w/desired"
  for subject in Mavergreen/other Mavergreen/demo;do
   printf 'desired\t%s\t%s\t%s\t%s\trepository\t%s\n' "$rule" "$subject" "$cap" "$expected" "$revision"
   case "$rule" in
    repo-public)value=public;;
    org-secret-only)value='[]';;
    *)value=;;
   esac
   observation=$(printf "$locator" "$subject")
   printf 'observation\t%s\t%s\toperator\tobserved\t%s\t%s\t2026-12-04T00:00:00Z\n' "$rule" "$subject" "$value" "$observation"
  done
  printf 'end\t9\n'
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 if [ "$rc" != 2 ] || [ -s "$w/out" ];then
  fail "mixed repository subjects accepted for $rule (exit $rc)"
 fi
done
for scenario in true false unreadable;do
 status=observed;value=$scenario;want=0;verdict=pass
 case "$scenario" in false)want=1;verdict=fail;;unreadable)status=cannot-read;value=-;want=2;verdict=blocked;;esac
 {
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print}' "$w/desired"
 printf 'desired\tautomerge-enabled\tMavergreen/demo\tgithub-automerge\ttrue\trepository\t%s\n' "$revision"
 printf 'observation\tautomerge-enabled\tMavergreen/demo\toperator\t%s\t%s\t/repos/Mavergreen/demo\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value"
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario canonical predicate returned $rc expected $want"; }
 if ! awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="automerge-enabled" && $3==verdict {n++} END{exit n!=1}' "$w/out";then fail 'canonical verdict identity lost';fi
done
# spec: scripts/policy/remote.sh -- visibility drift never authorizes changing a repository to public.
if ! awk -F '\t' '$1=="desired" && $2=="repo-public" && $3=="Mavergreen/demo" && $4=="github-repository-visibility" && $5=="public" {n++} END{exit n!=1}' "$w/desired";then
 fail 'native export omitted public repository visibility'
fi
for scenario in public private internal unknown missing denied;do
 status=observed;value=$scenario;want=2;verdict=blocked
 case "$scenario" in
  public)want=0;verdict=pass;;
  private|internal)want=1;verdict=fail;;
  missing|denied)status=$scenario;value=;;
 esac
 {
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print}' "$w/desired"
 printf 'desired\trepo-public\tMavergreen/demo\tgithub-repository-visibility\tpublic\trepository\t%s\n' "$revision"
 printf 'observation\trepo-public\tMavergreen/demo\toperator\t%s\t%s\t/repos/Mavergreen/demo\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value"
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario visibility returned $rc expected $want"; }
 if ! awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="repo-public" && $3==verdict {n++} $1=="intent" {bad=1} END{exit (n!=1 || bad)}' "$w/out";then
  fail "$scenario visibility did not return a canonical read-only verdict"
 fi
done
# spec: scripts/policy/remote.sh -- the fixed profile scope is independent of observed topic categories.
topic_rules='github-topics repository-family-topics repository-kind-topic repository-topic-validity repository-topics-exemption repository-subject-topics'
for id in $topic_rules;do
 if ! awk -F '\t' -v id="$id" '$1=="desired" && $2==id && $3=="Mavergreen/demo" && $4=="github-topics" {n++} END{exit n!=1}' "$w/desired";then
  fail "native export omitted $id"
 fi
done
family='"mavergreen","mavericks","macos","osx","retrocomputing"'
for scenario in valid no-subject many-subjects distinct-numeric missing-family extra-kind retired syntax embedded-spaces unreadable malformed duplicate-topic escaped-duplicate wrong-locator no-observations profile-lookalike profile;do
 repo=Mavergreen/demo;status=observed;value="[$family,\"cli\",\"test-fixture\"]"
 aggregate=pass;family_status=pass;kind=pass;validity=pass;exemption=pass;want=0;locator_repo=$repo
 case "$scenario" in
  no-subject)value="[$family,\"cli\"]";;
  many-subjects)value="[$family,\"cli\",\"one\",\"two\",\"three\",\"four\",\"five\",\"six\",\"seven\"]";;
  distinct-numeric)value="[$family,\"cli\",\"1\",\"01\"]";;
  missing-family)value='["mavericks","macos","osx","retrocomputing","cli"]';aggregate=fail;family_status=fail;want=1;;
  extra-kind)value="[$family,\"cli\",\"library\"]";aggregate=fail;kind=fail;want=1;;
  retired)value="[$family,\"cli\",\"macosx\"]";aggregate=fail;validity=fail;want=1;;
  syntax)value="[$family,\"cli\",\"-BAD\"]";aggregate=fail;validity=fail;want=1;;
  embedded-spaces)value='["mavergreen mavericks","macos","osx","retrocomputing","cli"]';aggregate=fail;family_status=fail;validity=fail;want=1;;
  unreadable)status=cannot-read;value=;aggregate=blocked;family_status=blocked;kind=blocked;validity=blocked;want=2;;
  malformed|duplicate-topic|escaped-duplicate)
   aggregate=blocked;family_status=blocked;kind=blocked;validity=blocked;want=2
   case "$scenario" in
    malformed)value='{"names":[]}';;
    duplicate-topic)value="[$family,\"cli\",\"cli\"]";;
    escaped-duplicate)value="[$family,\"cli\","'"\u0063li"]';;
   esac;;
  wrong-locator|no-observations|profile-lookalike)
   aggregate=blocked;family_status=blocked;kind=blocked;validity=blocked;want=2
   case "$scenario" in
    wrong-locator)locator_repo=Mavergreen/other;;
    profile-lookalike)repo=Mavergreen/.github-helper;locator_repo=$repo;status=cannot-read;value=;;
   esac;;
  profile)repo=Mavergreen/.github;locator_repo=$repo;status=cannot-read;value=;aggregate=not-applicable;family_status=not-applicable;kind=not-applicable;validity=not-applicable;exemption=not-applicable;;
 esac
 subject_status=pass
 case "$want:$scenario" in 1:*|0:profile)subject_status=not-applicable;;2:*)subject_status=blocked;;esac
 {
 awk -F '\t' -v repo="$repo" 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";if($2=="repository")$3=repo;print} $1=="desired" && $4=="github-topics" {$3=repo;print}' "$w/desired"
 if [ "$scenario" = no-observations ];then
  printf 'end\t11\n'
 else
  for id in $topic_rules;do
   printf 'observation\t%s\t%s\toperator\t%s\t%s\t/repos/%s/topics\t2026-12-04T00:00:00Z\n' "$id" "$repo" "$status" "$value" "$locator_repo"
  done
  printf 'end\t17\n'
 fi
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario topics returned $rc expected $want"; }
 if ! awk -F '\t' -v aggregate="$aggregate" -v family="$family_status" -v kind="$kind" -v validity="$validity" -v exemption="$exemption" -v subjects="$subject_status" -v scenario="$scenario" '
  BEGIN{expected["github-topics"]=aggregate;expected["repository-family-topics"]=family;expected["repository-kind-topic"]=kind;expected["repository-topic-validity"]=validity;expected["repository-topics-exemption"]=exemption;expected["repository-subject-topics"]=subjects}
  $1=="result" {
   if(expected[$2]!=$3 || seen[$2]++)bad=1
   if($2=="repository-topics-exemption" && exemption=="pass" && $5!="required")bad=1
   if($2=="repository-topics-exemption" && exemption=="not-applicable" && $6!="organization-profile-repository")bad=1
   if(($2=="github-topics" || $2=="repository-topic-validity") && scenario~/^(duplicate-topic|escaped-duplicate)$/ &&
      $6!="malformed-topics-observation")bad=1
   if(($2=="github-topics" || $2=="repository-subject-topics") && scenario=="no-subject" && $6!="add-repository-subject-topic")bad=1
   family_repair=($2=="github-topics" || $2=="repository-family-topics") && scenario=="missing-family"
   if(family_repair && $6!="add-family-topics:mavergreen")bad=1
   if(!family_repair && $6~/^add-family-topics:/)bad=1
   n++
  }
  $1=="intent" {bad=1}
  $1=="summary" {
   summaries++
   if($2!=(aggregate=="blocked"?"false":"true"))bad=1
  }
  END{exit (n!=6 || summaries!=1 || bad)}' "$w/out";then
  cat "$w/out" >&2
  fail "$scenario topics omitted the individual rule outcomes"
 fi
done
# spec: scripts/policy/remote.sh -- audit all protected organization secret names with metadata only.
if ! awk -F '\t' '$1=="desired" && $2=="org-secret-only" && $4=="github-organization-secret-shadowing" && $5=="MAVERICKS_VM_KEY,PINS_BOT_PRIVATE_KEY,SPARKLE_PRIVATE_KEY" {ok=1} END{exit !ok}' "$w/desired";then
 fail 'native export omitted the reserved organization secrets'
fi
for scenario in clear vm-shadow pins-shadow signing-shadow denied unknown duplicate;do
 status=observed;want=1;verdict=fail
 case "$scenario" in
  clear)value='[]';want=0;verdict=pass;;
  vm-shadow)value='["MAVERICKS_VM_KEY"]';;
  pins-shadow)value='["PINS_BOT_PRIVATE_KEY"]';;
  signing-shadow)value='["SPARKLE_PRIVATE_KEY"]';;
  denied)value=;status=denied;want=2;verdict=blocked;;
  unknown)value='["UNEXPECTED_SECRET"]';want=2;verdict=blocked;;
  duplicate)value='["SPARKLE_PRIVATE_KEY","SPARKLE_PRIVATE_KEY"]';want=2;verdict=blocked;;
 esac
 {
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print}' "$w/desired"
 printf 'desired\torg-secret-only\tMavergreen/demo\tgithub-organization-secret-shadowing\tMAVERICKS_VM_KEY,PINS_BOT_PRIVATE_KEY,SPARKLE_PRIVATE_KEY\trepository\t%s\n' "$revision"
 printf 'observation\torg-secret-only\tMavergreen/demo\toperator\t%s\t%s\t/repos/Mavergreen/demo/actions/secrets\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value"
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario secret shadows returned $rc expected $want"; }
 if ! awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="org-secret-only" && $3==verdict {n++} $1=="intent" {bad=1} END{exit (n!=1 || bad)}' "$w/out";then
  fail "$scenario secret shadows omitted the read-only rule result"
 fi
 if grep -q UNEXPECTED_SECRET "$w/out";then fail 'unrelated secret metadata escaped into report';fi
done
# spec: scripts/required-checks.sh -- only a real settled caller selects the branch metadata requirement.
if grep -q '^desired[[:space:]]settled-required[[:space:]]' "$w/desired";then fail 'settled audit became unconditional';fi
printf 'on: push\njobs:\n  settled:\n    uses: Mavergreen/shipyard/.github/workflows/ingredients-settled.yml@v1\n' > "$r/.github/workflows/ingredients-settled.yml"
git -C "$r" add .github/workflows/ingredients-settled.yml
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'adopt settled caller'
sh "$scripts/policy/remote.sh" export --root "$r" --repo Mavergreen/demo --revision HEAD > "$w/settled-desired"
if ! awk -F '\t' '$1=="desired" && $2=="settled-required" && $4=="github-required-checks" && $5=="ingredients-settled" {n++} END{exit n!=1}' "$w/settled-desired";then
 fail 'adopted settled caller omitted its branch metadata requirement'
fi
for scenario in classic ruleset unrelated absent denied malformed;do
 rc=0;want=0;verdict=pass;status=observed
 classic='"strict":false,"contexts":[],"checks":[]';rules='[]'
 case "$scenario" in
  classic)classic='"strict":false,"contexts":["ingredients-settled"],"checks":[]';;
  ruleset)rules='[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"ingredients-settled","integration_id":7}]}}]';;
  unrelated)rules='[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"future ingredients-settled","integration_id":7}]}}]';want=1;verdict=fail;;
  absent)want=1;verdict=fail;;
  denied)status=denied;want=2;verdict=blocked;;
  malformed)classic='"strict":false,"contexts":["ingredients-settled"]';want=2;verdict=blocked;;
 esac
 value=$(printf '{"schema":"github-required-check-metadata/v1","repository_id":123,"branch":"main","legacy":{%s},"rules":%s}' "$classic" "$rules")
 [ "$status" = observed ] || value=
 {
  awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print} $1=="desired" && $2=="settled-required" {print}' "$w/settled-desired"
  printf 'observation\tsettled-required\tMavergreen/demo\toperator\t%s\t%s\trequired-check-metadata:Mavergreen/demo/main\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value"
 } > "$w/input"
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario settled status returned $rc expected $want"; }
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="settled-required" && $3==verdict {ok=1} $1=="intent" {bad=1} END{exit !(ok && !bad)}' "$w/out" ||
  fail "$scenario settled status omitted a read-only verdict"
done

# spec: scripts/policy/remote.sh -- auditing configured branch contexts is independent of an authenticated PR producer proof.
{
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema"{print} $1=="identity"{if($2=="kind")$3="observations";print} $1=="desired" && $2=="remote-audit"{print}' "$w/desired"
 printf 'end\t6\n'
} > "$w/settings-no-context"
sh "$scripts/policy/remote.sh" evaluate < "$w/settings-no-context" > "$w/no-context-result" ||
 fail 'source with no context declaration required remote metadata'
awk -F '\t' '$1=="result" && $2=="remote-audit" && $3=="not-applicable" && $6=="no-source-declared-required-contexts" {found=1} END{exit !found}' "$w/no-context-result" ||
 fail 'no declared branch status became a successful provider audit'
printf 'on: pull_request\njobs:\n  conventions:\n    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1\n' > "$r/.github/workflows/conventions.yml"
git -C "$r" add .github/workflows/conventions.yml
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'adopt a second declared check'
sh "$scripts/policy/remote.sh" export --root "$r" --repo Mavergreen/demo --revision HEAD > "$w/settings-desired"
contexts=$(printf '%s\n' 'conventions / conventions' ingredients-settled | sh "$scripts/policy/format.sh" encode)
awk -F '\t' -v expected="declared-contexts:$contexts" '
 $1=="desired" && $2=="remote-audit" && $3=="Mavergreen/demo" && $4=="github-required-checks" && $5==expected {found++}
 END{exit found!=1}' "$w/settings-desired" || fail 'remote audit export did not preserve the exact source-declared contexts'
for scenario in configured wrong-label unrelated-rule denied wrong-locator missing-classic;do
 rc=0;want=0;verdict=pass;status=observed
 locator=required-check-metadata:Mavergreen/demo/main
 classic='"strict":false,"contexts":["conventions / conventions"],"checks":[]'
 rules='[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"ingredients-settled","integration_id":7}]}}]'
 case "$scenario" in
  wrong-label)classic='"strict":false,"contexts":["conventions/conventions"],"checks":[]';want=1;verdict=fail;;
  unrelated-rule)rules='[{"type":"update","parameters":{"required_status_checks":[{"context":"ingredients-settled"}]}}]';want=1;verdict=fail;;
  denied)status=denied;want=2;verdict=blocked;;
  wrong-locator)locator=required-check-metadata:Mavergreen/demo/other;want=2;verdict=blocked;;
  missing-classic)classic='"strict":false,"contexts":["conventions / conventions"]';want=2;verdict=blocked;;
 esac
 value=$(printf '{"schema":"github-required-check-metadata/v1","repository_id":123,"branch":"main","legacy":{%s},"rules":%s}' "$classic" "$rules")
 [ "$status" = observed ] || value=
 {
  awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print} $1=="desired" && $2=="remote-audit" {print}' "$w/settings-desired"
  printf 'observation\tremote-audit\tMavergreen/demo\toperator\t%s\t%s\t%s\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value" "$locator"
 } > "$w/input"
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario remote settings returned $rc expected $want"; }
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="remote-audit" && $3==verdict {found++} $1=="intent" {bad=1} END {exit (found!=1 || bad)}' "$w/out" ||
  fail "$scenario remote settings omitted its read-only outcome"
done
# spec: scripts/policy/remote.sh -- prove the selected workflow namespace and current provider policy before allowing producer evidence to be inapplicable.
r="$w/no-workflow-source"
mkdir "$r"
git -C "$r" init -q
git -C "$r" config user.email fixture@example.invalid
git -C "$r" config user.name Fixture
git -C "$r" config commit.gpgsign false
git -C "$r" config core.hooksPath /dev/null
git -C "$r" remote add origin https://github.com/Mavergreen/demo.git
printf '# Fixture\n' > "$r/README.md"
git -C "$r" add README.md
git -C "$r" commit -qm fixture
rev=$(git -C "$r" rev-parse HEAD)
remote="$scripts/policy/remote.sh"
format="$scripts/policy/format.sh"
export_read() {
  sh "$remote" export --root "$r" --repo Mavergreen/demo --revision HEAD
}
export_read >"$w/no-workflow-desired"
awk -F '\t' '$1=="desired" && $2=="github-required-checks" && $5=="no-workflows-at-selected-revision" {n++} END{exit n!=1}' "$w/no-workflow-desired" || { echo 'FAIL empty source lacked an exact workflow disposition'; exit 1; }
evaluation() {
  assertion=$1; proof=$2; configured=$3; status=$4
  rules_payload=${5:-[]}
  if [ "$configured" = yes ]; then contexts='["outside gate"]'; else contexts='[]'; fi
  observation=$(printf '{"schema":"github-required-check-metadata/v1","repository_id":42,"branch":"main","legacy":{"strict":false,"contexts":%s,"checks":[]},"rules":%s,"producer_evidence":{"scope":"selected-main-source","state":"source-current","reason":"current-main-revision","revision":"%s","jobs":[]}}' "$contexts" "$rules_payload" "$proof" | sh "$format" encode)
  {
    awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema"{print} $1=="identity"{if($2=="kind")$3="observations";print} $1=="desired" && $2=="github-required-checks"{print}' "$w/no-workflow-desired"
    printf 'observation\tgithub-required-checks\tMavergreen/demo\toperator\t%s\t%s\trequired-check-metadata:Mavergreen/demo/main\t2026-12-05T00:00:00Z\nend\t7\n' "$status" "$observation"
  } >"$w/input"
  rc=0;want=2
  [ "$assertion" != not-applicable ] || want=0
  sh "$remote" evaluate <"$w/input" >"$w/evaluated" || rc=$?
  [ "$rc" -eq "$want" ] || { printf 'unexpected evaluator status %s for %s with rules %s\n' "$rc" "$assertion" "$rules_payload"; exit 1; }
  awk -F '\t' -v expected="$assertion" '$1=="result" && $2=="github-required-checks" && $3==expected {n++} $1=="intent" {bad=1} END{exit n!=1 || bad}' "$w/evaluated" || { cat "$w/evaluated";exit 1; }
}
evaluation not-applicable "$rev" no observed
evaluation blocked ffffffffffffffffffffffffffffffffffffffff no observed
evaluation blocked "$rev" yes observed
evaluation blocked "$rev" no denied
evaluation not-applicable "$rev" no observed '[{"type":"deletion"}]'
evaluation blocked "$rev" no observed '[{}]'
evaluation blocked "$rev" no observed '[null]'
evaluation blocked "$rev" no observed '[{"type":" "}]'
evaluation blocked "$rev" no observed '[{"type":"required_status_checks ","parameters":{"required_status_checks":[{"context":"build"}]}}]'
grep -Fq 'malformed-required-check-metadata' "$w/evaluated"
evaluation blocked "$rev" no observed '[{"parameters":{"required_status_checks":[{"context":"build"}]}}]'
evaluation blocked "$rev" no observed '[{"type":"required_status_checks","parameters":{"required_status_checks":[]}}]'

mkdir -p "$r/.github/workflows"
workflow="$r/.github/workflows/ci.yml"
cat >"$workflow" <<'YAML'
on: push
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - run: echo test
YAML
git -C "$r" add .
git -C "$r" commit -qm 'push workflow'
export_read >"$w/push"
awk -F '\t' '$1=="desired" && $2=="github-required-checks" && length($5)==64 && $5~/^[a-f0-9]+$/ {n++} END{exit n!=1}' "$w/push"
git -C "$r" rm -q .github/workflows/ci.yml
export_read >"$w/staged-deletion"
awk -F '\t' '$1=="desired" && $2=="github-required-checks" && length($5)==64 && $5~/^[a-f0-9]+$/ {n++} END{exit n!=1}' "$w/staged-deletion"
workflow_revision=$(git -C "$r" rev-parse HEAD)
git -C "$r" replace "$workflow_revision" "$rev"
export_read >"$w/replaced-workflow-tree"
awk -F '\t' '$1=="desired" && $2=="github-required-checks" && length($5)==64 && $5~/^[a-f0-9]+$/ {n++} END{exit n!=1}' "$w/replaced-workflow-tree"
git -C "$r" replace -d "$workflow_revision" >/dev/null
git -C "$r" restore --source HEAD --staged --worktree .github/workflows/ci.yml
sed 's/on: push/on: pull_request/' "$workflow" >"$w/edit"
cp "$w/edit" "$workflow"
git -C "$r" add .
git -C "$r" commit -qm 'applicable PR workflow without a required gate'
if export_read >"$w/pr" 2>"$w/pr.error"; then echo 'FAIL applicable PR without a gate produced a trusted export';exit 1;fi
grep -F 'pull_request workflow needs a job' "$w/pr.error" >/dev/null
printf 'on: [\n' >"$workflow"
git -C "$r" add .
git -C "$r" commit -qm 'unsupported workflow'
if export_read >"$w/unknown" 2>"$w/unknown.error"; then echo 'FAIL an unknown workflow became an absence receipt';exit 1;fi

sh "$scripts/policy-check.sh" --list > "$w/list"
if ! awk -F '\t' '$1=="automerge-enabled" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage still hides the remote implementation';fi
if ! awk -F '\t' '$1=="repo-public" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage does not list repository visibility';fi
for id in $topic_rules;do
 if ! awk -F '\t' -v id="$id" '$1==id && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail "public coverage does not list $id";fi
done
if ! awk -F '\t' '$1=="org-secret-only" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage does not list organization secret shadowing';fi
if ! awk -F '\t' '$1=="remote-audit" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage does not list the remote settings audit';fi
if ! awk -F '\t' '$1=="settled-required" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage does not list settled status';fi
[ "$bad" = 0 ] || exit 1
printf 'PASS: policy-remote-contract\n'
