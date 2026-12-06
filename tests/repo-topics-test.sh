#!/bin/sh
# platform: host-agnostic
#   usage: repo-topics-test.sh
#          repo-topics.sh check holds a repo's GitHub topics to the family rule; setup-family-repo.sh
#          create writes them, settle refuses a repo that misses them, and audit-repo-settings.sh
#          reports one, all against a fake gh.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
SC="$here/../scripts"
passed=
work="$(mktemp -d "${TMPDIR:-/tmp}/repo-topics-test.XXXXXX")"
trap 'rc=$?; rm -rf "$work"; [ "$rc" -ne 0 ] || [ -n "$passed" ] || rc=1; exit $rc' EXIT

fail() { echo "FAIL: repo-topics-test: $*" >&2; exit 1; }
FAM="mavergreen mavericks macos osx retrocomputing"

ok() { sh "$SC/repo-topics.sh" check x "$@" >"$work/out" 2>&1 || fail "check refused $*: $(cat "$work/out")"; }
refused() {
  want=$1; shift
  if sh "$SC/repo-topics.sh" check x "$@" >"$work/out" 2>&1; then fail "check passed $* (wanted: $want)"; fi
  grep -q "$want" "$work/out" || fail "check of $* did not say '$want': $(cat "$work/out")"
}

ok $FAM cli openssh ssh
[ ! -s "$work/out" ] || fail "a complete set printed: $(cat "$work/out")"
ok $FAM cli
grep -q 'no subject topic' "$work/out" || fail "no warning without a subject topic"
# spec: scripts/repo-topics.sh -- subject count is advisory and never used to infer descriptive meaning.
for count in 0 1 2 6 7 14;do
 set -- $FAM cli
 n=0
 while [ "$n" -lt "$count" ];do n=$((n + 1));set -- "$@" "subject-$n";done
 sh "$SC/repo-topics.sh" check-rule subjects subject-review "$@" > "$work/subjects" 2> "$work/out" ||
  fail "subject review rejected a complete set with $count subjects"
 [ "$(cat "$work/subjects")" = "$count" ] || fail "subject review counted the family and kind in $count"
 if [ "$count" = 0 ];then
  grep -q 'warning: no subject topic' "$work/out" || fail "subject review omitted the advisory"
 else
  [ ! -s "$work/out" ] || fail "subject count $count invented a threshold warning"
 fi
done
# spec: scripts/repo-topics.sh -- only offer a family delta when every existing topic can be preserved.
missing=$(sh "$SC/repo-topics.sh" missing-family x macos cli openssh mavergreen mavericks)
[ "$missing" = "$(printf 'osx\nretrocomputing\n')" ] || fail 'missing family topic delta differs'
sh "$SC/repo-topics.sh" check x macos cli openssh mavergreen mavericks $missing || fail 'delta dropped an observed subject'
[ -z "$(sh "$SC/repo-topics.sh" missing-family x $FAM cli ssh)" ] || fail 'converged topic set proposed a change'
[ -z "$(sh "$SC/repo-topics.sh" missing-family .github)" ] || fail 'profile topic scope proposed a change'
for topics in 'macos ssh' 'macos cli library' 'macos macosx cli' 'macos cli cli' 'macos cli -bad';do
 if sh "$SC/repo-topics.sh" missing-family x $topics >"$work/out" 2>&1;then fail "proposed a delta for $topics";fi
done
set -- macos cli
n=0
while [ "$n" -lt 15 ];do n=$((n+1));set -- "$@" "subject-$n";done
if sh "$SC/repo-topics.sh" missing-family x "$@" >"$work/out" 2>&1;then fail 'a family delta exceeded the topic limit';fi
refused 'missing family topics: osx retrocomputing' mavergreen mavericks macos cli ssh
refused 'no kind topic' $FAM ssh
refused 'more than one kind topic: library cli' $FAM cli library ssh
refused 'retired topic macosx' $FAM cli macosx
refused "must start with" $FAM cli -ssh
refused "may hold only" $FAM cli sSh
refused "may hold only" $FAM cli c++
refused "longer than 50" $FAM cli abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijk
ok $FAM cli abcdefghijabcdefghijabcdefghijabcdefghijabcdefghij
refused "at most 20" $FAM cli s1 s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 s12 s13 s14 s15
sh "$SC/repo-topics.sh" check .github || fail ".github is not exempt"
[ "$(sh "$SC/repo-topics.sh" family | paste -sd' ' -)" = "$FAM" ] || fail "family list differs"
sh "$SC/repo-topics.sh" kinds | grep -qx toolchain || fail "kinds lacks toolchain"
set +e; sh "$SC/repo-topics.sh" check >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 2 ] || fail "check with no NAME exited $rc, not 2"

export STUB="$work/stub"
export STUB_MAIN=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
mkdir -p "$work/bin" "$STUB"
cat > "$work/bin/gh" <<'EOF'
#!/bin/sh
if [ -n "${GH_FORBIDDEN:-}" ];then : > "$STUB/provider-called";exit 99;fi
printf '%s %s %s\n' "$1" "$2" "${3-}" >> "$STUB/audit-paths"
case "$1 $2" in
  "api -H")
    [ "$3" = 'Accept: application/vnd.github.raw' ] || exit 98
    printf '%s\n' "$4" >> "$STUB/workflow-reads"
    case "$4" in
      repos/Mavergreen/good/contents/.github/workflows/release.yml)
        if [ -f "$STUB/default-release.yml" ];then cat "$STUB/default-release.yml";else cat "$STUB/release.yml";fi;;
      repos/Mavergreen/good/contents/.github/workflows/release.yml"?ref=$STUB_MAIN") cat "$STUB/release.yml";;
      repos/Mavergreen/good/contents/.github/workflows/legacy.yml|repos/Mavergreen/good/contents/.github/workflows/legacy.yml"?ref=$STUB_MAIN") cat "$STUB/legacy.yml";;
      *) exit 98;;
    esac
    exit $? ;;
  "repo view") [ -e "$STUB/exists" ]; exit ;;
  "repo create") echo "create $*" >> "$STUB/log"; : > "$STUB/exists"; exit 0 ;;
  "repo list") printf 'legacy\n' >> "$STUB/audit-calls"; cat "$STUB/list"; exit 0 ;;
  "api --paginate")
    case "$3" in
      repos/Mavergreen/*/branches?per_page=100)
        printf 'page\t0\n'
        exit 0 ;;
      repos/Mavergreen/*/actions/workflows?per_page=100)
        [ ! -e "$STUB/workflows-denied" ] || exit 1
        if [ -f "$STUB/workflows" ]; then cat "$STUB/workflows"; else echo 'total 0'; fi
        exit ;;
      'orgs/Mavergreen/repos?type=all&per_page=100') ;;
      *) exit 98 ;;
    esac
    printf 'paginated\n' >> "$STUB/audit-calls"
    cat "$STUB/list"
    [ ! -e "$STUB/list-incomplete" ]
    exit ;;
esac
if [ "$1" = api ] && [ "$2" = -X ]; then
  printf '%s %s ' "$3" "$4" >> "$STUB/log"; cat >> "$STUB/log"; exit 0
fi
case "$2" in
  */topics) [ -e "$STUB/topics" ] || exit 1; cat "$STUB/topics"; exit 0 ;;
  */git/ref/heads/main)
    [ "${3-}" = --jq ] && [ "$#" -eq 4 ] || exit 98
    [ ! -e "$STUB/main-unavailable" ] || exit 1
    main=$STUB_MAIN
    if [ -f "$STUB/main-move" ] && [ -f "$STUB/main-seen" ];then main=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb;fi
    : > "$STUB/main-seen"
    printf '{"ref":"refs/heads/main","object":{"type":"commit","sha":"%s"}}\n' "$main" | jq -r "$4"
    exit $? ;;
  */branches/main/protection)
    if [ -f "$STUB/protection-error" ];then
      printf '%s\n' '{"message":"Branch not protected"}'
      cat "$STUB/protection-error" >&2
      exit 1
    fi
    [ "$3" = --jq ] && [ "$#" -eq 4 ] || exit 98
    jq -r "$4" < "$STUB/protection.json";exit $? ;;
  */branches/main) exit 1 ;;
  */actions/permissions/workflow) echo read-no-approve; exit 0 ;;
  */contents/*) exit 1 ;;
  repos/Mavergreen/*)
    if [ -f "$STUB/repository-settings" ];then
      if [ "${3-}" = --jq ];then jq -r "$4" < "$STUB/repository-settings";else cat "$STUB/repository-settings";fi
      exit $?
    fi
    if [ -f "$STUB/automerge-off" ];then automerge=false;else automerge=true;fi
    case "${4-}" in
      .visibility) echo public ;;
      .allow_auto_merge) echo "$automerge" ;;
      '') printf '{"full_name":"%s","visibility":"public","allow_auto_merge":%s}\n' "${2#repos/}" "$automerge" ;;
      *) echo main ;;
    esac
    exit 0 ;;
esac
echo "stub gh: unexpected $*" >&2; exit 1
EOF
chmod +x "$work/bin/gh"
PATH="$work/bin:$PATH"

printf '%s\n' $FAM cli thing > "$STUB/topics"
sh "$SC/setup-family-repo.sh" create newthing "Thing for Mavericks" cli thing >"$work/out" 2>&1 \
  || fail "create failed: $(cat "$work/out")"
grep -qx 'PUT repos/Mavergreen/newthing/topics {"names":\["mavergreen","mavericks","macos","osx","retrocomputing","cli","thing"\]}' "$STUB/log" \
  || fail "create did not write the topics: $(cat "$STUB/log")"

rm -f "$STUB/log" "$STUB/exists" "$STUB/topics"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" cli thing >"$work/out" 2>&1; then fail "create passed with unreadable topics"; fi
grep -q "could not read Mavergreen/newthing's topics" "$work/out" || fail "settle did not read the topics back: $(cat "$work/out")"
rm -f "$STUB/log" "$STUB/exists"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" thing other >"$work/out" 2>&1; then fail "create took no kind"; fi
grep -q 'no kind topic' "$work/out" || fail "create did not name the missing kind: $(cat "$work/out")"
[ ! -e "$STUB/log" ] || fail "create wrote something before refusing its topics: $(cat "$STUB/log")"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" cli >/dev/null 2>&1; then fail "create took no subject"; fi
if sh "$SC/setup-family-repo.sh" create newthing "Thing" cli 'two words' >"$work/out" 2>&1; then fail "create split an invalid subject into valid topics"; fi
grep -q 'may hold only a-z' "$work/out" || fail "create did not reject the exact malformed subject"
[ ! -e "$STUB/log" ] || fail "create without a subject wrote something"

# spec: scripts/setup-family-repo.sh -- create planning is read-only and preserves the exact kind and subject argument roles.
GH_FORBIDDEN=1 sh "$SC/setup-family-repo.sh" create-plan newthing "Thing for Mavericks" cli thing other > "$work/create-plan" 2> "$work/out" ||
 fail "read-only create plan refused a valid intent: $(cat "$work/out")"
grep -qx '{"names":\["mavergreen","mavericks","macos","osx","retrocomputing","cli","thing","other"\]}' "$work/create-plan" ||
 fail "create plan returned the wrong topic payload"
[ ! -e "$STUB/provider-called" ] && [ ! -e "$STUB/log" ] && [ ! -e "$STUB/exists" ] || fail "create plan contacted the provider"
# spec: scripts/policy/explain/repo-create-approved.md -- digest and exact arguments are compared before any provider call.
GH_FORBIDDEN=1 sh "$SC/setup-family-repo.sh" create-review newthing "Thing for 100% Mavericks" cli thing other > "$work/create-review"
sh "$SC/policy/format.sh" validate "$work/create-review"
review_digest=$(awk -F '\t' '$1=="identity" && $2=="proposal-sha256" {print $3}' "$work/create-review")
[ "${#review_digest}" = 64 ] || fail "create review lost its proposal digest"
awk -F '\t' '
 $1=="identity" && $2=="repository" && $3=="Mavergreen/newthing" {repo++}
 $1=="identity" && $2=="description" && $3=="Thing for 100%25 Mavericks" {desc++}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="repository-settings" && $3~/"visibility":"public"/ {settings++}
 $1=="identity" && $2=="actions-settings" && $3~/"default_workflow_permissions":"read"/ {actions++}
 END{exit !(repo==1 && desc==1 && authority==1 && settings==1 && actions==1)}' "$work/create-review" ||
 fail "create review lost its bound description or initial settings"
for change in description repository topic;do
 case "$change" in
  description)set -- newthing "Changed description" cli thing other;;
  repository)set -- another "Thing for 100% Mavericks" cli thing other;;
  topic)set -- newthing "Thing for 100% Mavericks" cli thing different;;
 esac
 if GH_FORBIDDEN=1 sh "$SC/setup-family-repo.sh" create-reviewed "$review_digest" "$@" > "$work/out" 2>&1;then
  fail "create reviewed accepted changed $change"
 fi
 grep -qF 'create proposal differs from the reviewed digest' "$work/out" || fail "changed create scope was not refused"
done
[ ! -e "$STUB/provider-called" ] && [ ! -e "$STUB/log" ] && [ ! -e "$STUB/exists" ] || fail "create review contacted the provider"
printf '%s\n' $FAM cli thing other > "$STUB/topics"
sh "$SC/setup-family-repo.sh" create-reviewed "$review_digest" newthing "Thing for 100% Mavericks" cli thing other > "$work/out" 2>&1 ||
 fail "matching create review failed at the simulated provider"
grep -qF 'create repo create Mavergreen/newthing --public --description Thing for 100% Mavericks --disable-wiki' "$STUB/log" ||
 fail "matching review did not create the exact simulated repository"
grep -qF 'PUT repos/Mavergreen/newthing/topics' "$STUB/log" || fail "matching review did not write topics to the simulated repository"
rm -f "$STUB/log" "$STUB/exists" "$STUB/topics"
for scenario in reused-family repeated-subject misplaced-kind;do
 case "$scenario" in
  reused-family)set -- cli macos;;
  repeated-subject)set -- cli thing thing;;
  misplaced-kind)set -- thing cli;;
 esac
 if sh "$SC/setup-family-repo.sh" create newthing "Thing" "$@" > "$work/out" 2>&1;then fail "create accepted $scenario";fi
 [ ! -e "$STUB/log" ] && [ ! -e "$STUB/exists" ] || fail "create mutated with $scenario"
done
printf '%s\n' $FAM cli different > "$STUB/topics"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" cli thing > "$work/out" 2>&1;then
 fail "create passed a provider readback that changed the approved subject set"
fi
grep -q 'topics differ from the approved create plan' "$work/out" || fail "create omitted the exact subject readback mismatch"
rm -f "$STUB/log" "$STUB/exists"

: > "$STUB/exists"
printf 'mavergreen\nmavericks\nmacos\ncli\nthing\n' > "$STUB/topics"
if sh "$SC/setup-family-repo.sh" settle newthing >"$work/out" 2>&1; then fail "settle passed a repo missing family topics"; fi
grep -q 'missing family topics: osx retrocomputing' "$work/out" || fail "settle did not name them: $(cat "$work/out")"
grep -q 'gh repo edit Mavergreen/newthing --add-topic' "$work/out" || fail "settle did not name the fix"
grep -q '^PATCH repos/Mavergreen/newthing ' "$STUB/log" || fail "settle stopped before writing the settings"
printf '%s\n' $FAM cli thing > "$STUB/topics"
sh "$SC/setup-family-repo.sh" settle newthing >"$work/out" 2>&1 || fail "settle refused good topics: $(cat "$work/out")"

printf '%s\n' "good $FAM cli thing" "bare" ".github" > "$STUB/list"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail "the audit passed a repo with no topics"; fi
grep -q '^bare  *-> topics: missing family topics: mavergreen mavericks macos osx retrocomputing$' "$work/out" \
  || fail "the audit did not report bare's topics: $(cat "$work/out")"
grep -q '^bare  *-> topics: no kind topic' "$work/out" || fail "the audit did not report bare's kind"
if grep -q -- '^good  *-> topics\|^\.github  *-> topics' "$work/out"; then fail "the audit flagged a compliant repo: $(cat "$work/out")"; fi
grep -q 'audit-repo-settings: 1 setting' "$work/out" || fail "the audit counted other than one fault: $(cat "$work/out")"
[ "$(cat "$STUB/audit-calls")" = paginated ] || fail 'topic audit did not reuse one complete repository enumeration'

printf '%s\n' "good $FAM cli thing" > "$STUB/list"
sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1 || fail "the audit refused a compliant org: $(cat "$work/out")"

# spec: scripts/audit-repo-settings.sh -- a missing workflow and a failed or clipped inventory are distinct.
: > "$STUB/workflows-denied"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail 'audit classified an unreadable workflow inventory as a non-product'; fi
grep -q 'workflow inventory unavailable' "$work/out" || fail 'audit omitted the missing workflow evidence'
rm "$STUB/workflows-denied"
printf 'total 2\nworkflow 10 .github%%2Fworkflows%%2Fci.yml active\n' > "$STUB/workflows"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail 'audit accepted an incomplete workflow inventory'; fi
grep -q 'workflow inventory unavailable' "$work/out" || fail 'audit omitted missing workflow pages'
printf 'total 2\nworkflow 10 .github%%2Fworkflows%%2Fci.yml active\nworkflow 10 .github%%2Fworkflows%%2Frelease.yml active\n' > "$STUB/workflows"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail 'audit accepted duplicate workflow IDs'; fi
grep -q 'workflow inventory unavailable' "$work/out" || fail 'audit omitted contradictory workflow rows'
printf 'total 1\nworkflow 10 .github%%2Fworkflows%%2Frelease.yml disabled_manually\n' > "$STUB/workflows"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail 'audit treated a disabled release workflow as absent'; fi
grep -q 'release.yml is disabled_manually' "$work/out" || fail 'audit omitted the disabled release workflow'
rm "$STUB/workflows"

# spec: scripts/audit-repo-settings.sh -- a later-page failure invalidates already-returned rows.
: > "$STUB/list-incomplete"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail 'audit accepted a partial list'; fi
grep -q 'could not list' "$work/out" || fail 'audit silently processed a partial list'
rm "$STUB/list-incomplete"

# spec: scripts/audit-repo-settings.sh -- unusable inventory identities stop the audit before any repository read.
audit_inventory_rejected() {
  : > "$STUB/audit-paths"
  if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail "audit accepted $2";fi
  grep -Fq "$1" "$work/out" || fail "audit did not diagnose $2"
  [ "$(cat "$STUB/audit-paths")" = 'api --paginate orgs/Mavergreen/repos?type=all&per_page=100' ] ||
    fail "audit started repository reads for $2"
  if grep -q '^REPO ' "$work/out";then fail "audit printed a verdict table for $2";fi
}
for duplicate in identical case-alias;do
  case "$duplicate" in
    identical) printf '%s\n' "good $FAM cli thing" "good $FAM cli thing" > "$STUB/list";;
    case-alias) printf '%s\n' "good $FAM cli thing" 'Good cli' > "$STUB/list";;
  esac
  audit_inventory_rejected 'repeated repository name' "the $duplicate repository repeat"
done
for invalid_name in . ..;do
  printf '%s\n' "good $FAM cli thing" "$invalid_name $FAM cli thing" > "$STUB/list"
  audit_inventory_rejected 'invalid repository name' "repository name $invalid_name"
done

printf '%s\n' "good $FAM cli" > "$STUB/list"
sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1 || fail 'audit treated the missing subject warning as drift'
grep -q '^good  *-> topics: warning: no subject topic' "$work/out" || fail 'audit omitted the subject warning'

# spec: scripts/audit-repo-settings.sh -- real typed job names survive a direct and local reusable workflow read with PyYAML unavailable.
cat > "$work/bin/python3" <<'EOF'
#!/bin/sh
: > "$STUB/python-used"
exit 99
EOF
chmod 755 "$work/bin/python3"
printf 'total 1\nworkflow 10 .github%%2Fworkflows%%2Frelease.yml active\n' > "$STUB/workflows"
protection_contexts() {
  printf '{"required_status_checks":{"contexts":%s}}\n' "$1" > "$STUB/protection.json"
}
protection_contexts '["Native, Mavericks 100%","implicit-id","Required Mac / Guest, Tests","Required Mac / guest-id"]'
cat > "$STUB/release.yml" <<'EOF'
name: release
on: push
jobs:
  explicit-id:
    name: 'Native, Mavericks 100%'
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
      - uses: Mavergreen/mavericks-vm@v1
  implicit-id:
    runs-on: ubuntu-latest
    steps:
      - uses: MAVERGREEN/MAVERICKS-VM@v1
  host-id:
    name: Required Mac
    uses: ./.github/workflows/legacy.yml
  external-id:
    uses: Mavergreen/external/.github/workflows/smoke.yml@v1
EOF
cat > "$STUB/legacy.yml" <<'EOF'
name: callee
on: workflow_call
jobs:
  guest:
    name: 'Guest, Tests'
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
  guest-id:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
  unsupported-depth:
    uses: ./.github/workflows/deeper.yml
EOF
sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1 || fail "native workflow audit refused exact contexts: $(cat "$work/out")"
[ ! -e "$STUB/python-used" ] || fail 'workflow audit invoked Python'
[ "$(wc -l < "$STUB/workflow-reads" | tr -d ' ')" = 2 ] || fail 'audit read beyond one local reusable level'
grep -Eq '^repos/Mavergreen/good/contents/\.github/workflows/release\.yml(\?ref=[a-f0-9]{40})?$' "$STUB/workflow-reads" || fail 'audit omitted release workflow read'
grep -Eq '^repos/Mavergreen/good/contents/\.github/workflows/legacy\.yml(\?ref=[a-f0-9]{40})?$' "$STUB/workflow-reads" || fail 'audit omitted local workflow read'
grep -qF 'Native, Mavericks 100%,implicit-id,Required Mac / Guest, Tests,Required Mac / guest-id' "$work/out" ||
  fail 'audit changed the printable contexts'
# spec: scripts/policy/explain/remote-audit.md -- auto-merge drift is separate from protection and never changes settings.
: > "$STUB/automerge-off"
: > "$STUB/audit-paths"
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit accepted disabled auto-merge on an active release workflow';fi
grep -Eq '^good +public +false +.*Native, Mavericks 100%' "$work/out" ||
 fail 'audit did not report both disabled auto-merge and exact readable classic protection'
if grep -Eq '^(api -X |repo edit )|/check-runs' "$STUB/audit-paths";then
 fail 'the settings audit attempted a write or claimed a separate PR check observation'
fi
rm "$STUB/automerge-off"
# spec: scripts/audit-repo-settings.sh -- typed repository data must belong to the requested repo.
invalid_settings=
for record in '{"full_name":"Mavergreen/good","visibility":"public","allow_auto_merge":"true"}' \
 '{"full_name":"Mavergreen/different","visibility":"public","allow_auto_merge":true}';do
 printf '%s\n' "$record" > "$STUB/repository-settings"
 : > "$STUB/audit-paths"
 if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then
  invalid_settings="$invalid_settings $record"
 else
  grep -Fq 'repository settings unavailable' "$work/out" || fail 'audit lost unavailable repository settings'
  case "$record" in
   *Mavergreen/different*)
    if grep -Eq '/actions/workflows|/branches/main/protection' "$STUB/audit-paths";then
     fail 'audit read workflow or protection data after a repository identity mismatch'
    fi;;
  esac
 fi
done
rm "$STUB/repository-settings"
[ -z "$invalid_settings" ] || fail "audit accepted malformed or mismatched repository settings:$invalid_settings"
cp "$STUB/workflows" "$STUB/active-workflows"
printf 'total 0\n' > "$STUB/workflows"
printf '%s\n' '{"full_name":"mavergreen/GOOD","visibility":"public"}' > "$STUB/repository-settings"
: > "$STUB/audit-paths"
sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1 ||
 fail 'audit refused optional auto-merge metadata without a release workflow'
grep -Eq '^good +public +[?] +[(]no release.yml in the complete workflow inventory[)]$' "$work/out" ||
 fail 'audit lost the known visibility and unrequired auto-merge evidence'
[ "$(grep -c '^api repos/Mavergreen/good $' "$STUB/audit-paths")" = 1 ] ||
 fail 'audit did not bind repository settings to a single response'
mv "$STUB/active-workflows" "$STUB/workflows"
rm "$STUB/repository-settings"
protection_contexts '["prefix,Native, Mavericks 100%,suffix","implicit-id","Required Mac / Guest, Tests","Required Mac / guest-id"]'
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit split a provider context at its literal commas';fi
grep -qF 'main does not require Native, Mavericks 100%, its 10.9 acceptance job' "$work/out" ||
  fail 'audit did not name the exact absent check'
protection_contexts '["explicit-id","Required Mac / guest","unrelated"]'
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit accepted job IDs where GitHub uses declared names';fi
[ "$(grep -cF 'main does not require' "$work/out")" = 4 ] || fail "audit did not report each exact named check once: $(cat "$work/out")"
for check in 'Native, Mavericks 100%' implicit-id 'Required Mac / Guest, Tests' 'Required Mac / guest-id';do
 grep -qF "main does not require $check, its 10.9 acceptance job" "$work/out" || fail "audit lost $check"
done

# spec: scripts/audit-repo-settings.sh -- unobservable protection does not establish a missing requirement.
for error_code in 403 404 503;do
  printf 'gh: Error (HTTP %s)\n' "$error_code" > "$STUB/protection-error"
  : > "$STUB/workflow-reads"
  if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail "audit passed unavailable HTTP $error_code protection";fi
  grep -qF 'classic branch protection unavailable' "$work/out" || fail "audit misclassified HTTP $error_code as known protection"
  if grep -Eq 'main does not require|Branch not protected|^ +fix:' "$work/out";then
    fail "audit treated the HTTP $error_code response as required-check metadata"
  fi
  [ ! -s "$STUB/workflow-reads" ] || fail 'audit read job names without protection evidence'
done
rm "$STUB/protection-error"
for invalid_contexts in 'null' '{}' '[7]' '[""]' '["forged\ncontext"]';do
  protection_contexts "$invalid_contexts"
  if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail "audit accepted invalid context evidence: $invalid_contexts";fi
  grep -qF 'classic branch protection unavailable' "$work/out" || fail 'audit did not diagnose malformed context evidence'
  if grep -qF 'main does not require' "$work/out";then fail 'audit inferred missing checks from malformed context evidence';fi
done
protection_contexts '[]'
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit accepted observed empty contexts';fi
grep -qF 'NONE (protected, but no required check)' "$work/out" || fail 'audit lost the observed empty protection result'
[ "$(grep -cF 'main does not require' "$work/out")" = 4 ] || fail 'audit did not compare known empty contexts'
protection_contexts '["NONE reported","Native, Mavericks 100%","implicit-id","Required Mac / Guest, Tests","Required Mac / guest-id"]'
sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1 || fail 'audit mistook a context name for its empty result marker'

# spec: scripts/audit-repo-settings.sh -- compare main protection with main workflow bytes even with a different default branch.
cat > "$STUB/default-release.yml" <<'YAML'
on:
  push:
jobs:
  unrelated:
    runs-on: ubuntu-latest
    steps:
      - run: echo default branch
YAML
protection_contexts '["unrelated"]'
: > "$STUB/workflow-reads"
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit accepted protection based on the unrelated default branch';fi
grep -qF 'main does not require Native, Mavericks 100%, its 10.9 acceptance job' "$work/out" ||
 fail 'audit missed the required context on main'
for file in release legacy;do
 grep -qxF "repos/Mavergreen/good/contents/.github/workflows/$file.yml?ref=$STUB_MAIN" "$STUB/workflow-reads" ||
  fail "audit did not pin $file to the selected main commit"
done
rm "$STUB/default-release.yml"
protection_contexts '["Native, Mavericks 100%","implicit-id","Required Mac / Guest, Tests","Required Mac / guest-id"]'
rm -f "$STUB/main-seen"
: > "$STUB/main-move"
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit passed main after the revision changed';fi
grep -qF 'main revision changed or became unavailable' "$work/out" || fail 'audit did not report main revision drift'
if grep -Eq 'main does not require|^ +fix:' "$work/out";then fail 'audit inferred drift from a moved main';fi
rm "$STUB/main-move"
: > "$STUB/main-unavailable"
: > "$STUB/workflow-reads"
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit passed unavailable main';fi
grep -qF 'main revision unavailable' "$work/out" || fail 'audit did not report missing main evidence'
[ ! -s "$STUB/workflow-reads" ] || fail 'audit fetched workflows without a main revision'
rm "$STUB/main-unavailable"
mv "$STUB/legacy.yml" "$STUB/unavailable-callee"
if sh "$SC/audit-repo-settings.sh" > "$work/out" 2>&1;then fail 'audit accepted an unreadable local callee';fi
grep -qF "cannot read release.yml's jobs" "$work/out" || fail 'audit omitted the unreadable callee status'
[ ! -e "$STUB/python-used" ] || fail 'failure path invoked Python'

# spec: scripts/setup-family-repo.sh -- a returned topic stays one API item and a missing subject stays advisory.
printf '%s\n' 'mavergreen mavericks' macos osx retrocomputing cli > "$STUB/topics"
if sh "$SC/setup-family-repo.sh" settle newthing >"$work/out" 2>&1; then fail 'settle split one invalid response topic into two valid names'; fi
grep -q 'gh repo edit Mavergreen/newthing --add-topic' "$work/out" || fail 'settle did not report the corrective command'
printf '%s\n' $FAM cli > "$STUB/topics"
sh "$SC/setup-family-repo.sh" settle newthing >"$work/out" 2>&1 || fail 'settle rejected the advisory missing subject'
grep -q 'warning: no subject topic' "$work/out" || fail 'settle omitted the subject warning'
sh "$SC/policy-check.sh" --list > "$work/list"
for id in repository-subject-topics repository-topics-audit repository-topics-create repository-topics-settle;do
 awk -F '\t' -v id="$id" '$1==id && $2=="implemented" {found++} END{exit found!=1}' "$work/list" ||
  fail "registered public policy does not advertise $id"
done
passed=1; echo "PASS: repo-topics"
