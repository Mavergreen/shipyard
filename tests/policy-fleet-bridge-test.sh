#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- remote audits delegate read-only to host Fleet and require complete source-bound configuration evidence.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
scripts=$(CDPATH='' cd "$scripts" && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-fleet-bridge.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows" "$w/host-bin"
printf 'on:\n  push:\n    branches: [main]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo test\n' > "$r/.github/workflows/ci.yml"
mkdir "$r/component"
printf 'component\n' > "$r/component/INGREDIENTS.md"
git -C "$r" add .
git -C "$r" -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm fixture
git -C "$r" remote add origin https://github.com/Mavergreen/demo.git
repo=Mavergreen/demo
make_report() {
sh "$scripts/policy/remote.sh" export --root "$r" --repo "$repo" --revision HEAD > "$w/desired"
audit_time=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
awk -F '\t' -v repo="$repo" '
 function exempt(i) {return repo=="Mavergreen/.github" && cap[i]=="github-topics"}
 BEGIN {print "{\"schema\":\"fleet/v1\",\"command\":\"configure\",\"generated\":\"2026-12-03T00:00:00Z\",\"complete\":true,\"observed_at\":\"2026-12-03T00:00:00Z\",\"checked\":{\"repos\":1,\"prs\":0,\"issues\":0,\"runs\":0},\"principal\":{\"id\":7,\"login\":\"operator\",\"host\":\"github.com\",\"token_kind\":\"unknown\"},\"credential_diagnostics\":[],\"operations\":[],\"pending_interaction\":[],\"results\":[],"}
 $1=="identity" {v[$2]=$3}
 $1=="desired" {rule[++n]=$2;cap[n]=$4;subject[n]=$3}
 END {
  printf "\"policy_version\":\"%s\",\"source_revision\":\"%s\",\"source_digest\":\"%s\",",v["policy-version"],v["source-revision"],v["source-sha256"]
  printf "\"capabilities\":["
  for(i=1;i<=n;i++)printf "%s{\"rule\":\"%s\",\"subject\":\"%s\",\"capability\":\"%s\",\"principal\":\"github.com/operator\",\"status\":\"%s\",\"locator\":\"metadata:%s\",\"sampled_at\":\"2026-12-03T00:00:00Z\"}",(i>1?",":""),rule[i],subject[i],cap[i],(exempt(i)?"cannot-read":"observed"),rule[i]
  printf "],\"verdicts\":["
  for(i=1;i<=n;i++)printf "%s{\"rule\":\"%s\",\"subject\":\"%s\",\"status\":\"%s\",\"observed\":\"fixture metadata\",\"remedy\":\"-\"}",(i>1?",":""),rule[i],subject[i],(exempt(i)?"not-applicable":"pass")
  print "]}"
 }' "$w/desired" > "$w/report.json"
sed "s/2026-12-03T00:00:00Z/$audit_time/g" "$w/report.json" > "$w/current-report"
cp "$w/current-report" "$w/report.json"
cp "$w/report.json" "$w/good-report"
 FLEET_TEST_ROOT=$(CDPATH='' cd "$r" && pwd -P)
 FLEET_TEST_REVISION=$(awk -F '\t' '$1=="identity" && $2=="source-revision" {print $3}' "$w/desired")
 FLEET_TEST_BASE_TIME=$audit_time
 FLEET_TEST_POLICY_VERSION=$(awk -F '\t' '$1=="identity" && $2=="policy-version" {print $3}' "$w/desired")
 FLEET_TEST_REPOSITORY=$repo
 export FLEET_TEST_POLICY_VERSION FLEET_TEST_REPOSITORY
 export FLEET_TEST_ROOT FLEET_TEST_REVISION FLEET_TEST_BASE_TIME
}
make_report
cat > "$w/host-bin/mavergreen-fleet" <<'FLEET'
#!/bin/sh
set -eu
printf 'entered\n' > "$FLEET_TEST_ENTERED"
[ "$#" = 8 ] && [ "$1:$2:$3:$5:$7" = --json:configure:--repo:--root:--revision ] &&
 [ "$4" = "$FLEET_TEST_REPOSITORY" ] && [ "$6" = "$FLEET_TEST_ROOT" ] && [ "$8" = "$FLEET_TEST_REVISION" ] || exit 95
case "$SHIPYARD_SCRIPTS/" in "$FLEET_TEST_ROOT/"*)exit 96;;esac
[ "$(sh "$SHIPYARD_SCRIPTS/policy/code-digest.sh")" = "$FLEET_TEST_POLICY_VERSION" ] || exit 97
printf '%s\n' "$@" > "$FLEET_TEST_ARGS"
pwd -P > "$FLEET_TEST_CWD"
printf '%s\n' "$SHIPYARD_SCRIPTS" > "$FLEET_TEST_POLICY"
fresh_time=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
sed "s/$FLEET_TEST_BASE_TIME/$fresh_time/g" "$FLEET_TEST_REPORT"
if [ -n "${FLEET_TEST_MUTATE-}" ];then printf 'changed\n' >> "$FLEET_TEST_MUTATE";fi
if [ -n "${FLEET_TEST_ORIGIN-}" ];then git -C "$FLEET_TEST_ROOT" remote set-url origin "$FLEET_TEST_ORIGIN";fi
exit "${FLEET_TEST_STATUS:-0}"
FLEET
chmod 755 "$w/host-bin/mavergreen-fleet"
FLEET_TEST_ENTERED=$w/provider-entered;export FLEET_TEST_ENTERED
FLEET_TEST_ARGS=$w/args;FLEET_TEST_CWD=$w/cwd;FLEET_TEST_POLICY=$w/policy;FLEET_TEST_REPORT=$w/report.json;FLEET_TEST_BASE_TIME=$audit_time
export FLEET_TEST_ARGS FLEET_TEST_CWD FLEET_TEST_POLICY FLEET_TEST_REPORT FLEET_TEST_BASE_TIME
rc=0
PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: complete read-only Fleet audit returned $rc expected 0";cat "$w/error";exit 1; }
awk -F '\t' '$1=="identity" && $2=="scope" && $3=="fleet-configuration-audit" {scope=1} $1=="result" && ($2~/^github-/ || $2=="automerge-enabled") && $3=="pass" {n++} END{exit !(scope && n==4)}' "$w/out" || { echo 'FAIL: complete Fleet subjects were not represented';exit 1; }
awk -F '\t' '$1=="result" && $2=="automerge-enabled" && $3=="pass" {ok=1} $1=="result" && $2=="github-automerge" {bad=1} END{exit !(ok && !bad)}' "$w/out" || { echo 'FAIL: public remote audit omitted its canonical registry leaf';exit 1; }
readiness_matches() {
 awk -F '\t' -v expected="$1" -v readiness="$2" '
  $1=="summary" {summaries++;pending=$10}
  $1=="identity" && $2=="adoption-readiness" {identities++;observed=$3}
  END{exit !(summaries==1 && pending==expected && identities==1 && observed==readiness)}
 ' "$w/out" || { echo "FAIL: Fleet slice did not report $1 deferred contracts and adoption readiness $2";cat "$w/out";exit 1; }
}
deferred=$(awk -F '\t' '$8=="planned" {n++} END{print n+0}' "$scripts/policy/registry.tsv")
readiness=not-asserted;[ "$deferred" = 0 ] || readiness=incomplete
readiness_matches "$deferred" "$readiness"
[ "$(cat "$w/policy")" = "$scripts" ] || { echo 'FAIL: Fleet used another policy installation';exit 1; }
[ "$(cat "$w/cwd")" != "$r" ] || { echo 'FAIL: Fleet ran from product cwd';exit 1; }
if grep -e '^--apply$' -e '^--dry-run$' "$w/args" > /dev/null;then echo 'FAIL: read-only audit requested another mode';exit 1;fi
# spec: scripts/policy/fleet-bridge-read.awk -- exercise both parent migration states through the native adapter without mutating the selected installation.
selected_scripts=$scripts
mkdir "$w/parent"
cp -pR "$scripts" "$w/parent/scripts"
scripts=$w/parent/scripts
awk -F '\t' '$8!="planned"' "$selected_scripts/policy/registry.tsv" > "$scripts/policy/registry.tsv"
for readiness in not-asserted incomplete;do
 deferred=0
 if [ "$readiness" = incomplete ];then
  awk -F '\t' 'BEGIN{OFS=FS} {if($1=="rosetta-build-alternative"){$4="-";$8="planned";$12="pending"};print}' "$scripts/policy/registry.tsv" > "$w/planned-registry"
  mv "$w/planned-registry" "$scripts/policy/registry.tsv"
  deferred=1
 fi
 make_report
 rm -f "$w/out"
 PATH="$w/host-bin:$PATH" sh "$scripts/policy/fleet-bridge.sh" --root "$r" --repo "$repo" --out "$w/out" > /dev/null 2> "$w/error" || {
  echo "FAIL: native Fleet audit did not complete with parent readiness $readiness";cat "$w/error";exit 1;
 }
 readiness_matches "$deferred" "$readiness"
done
scripts=$selected_scripts
make_report
default_run() {
 expected=$1;rc=0
 PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r" --repo-state --format records > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: default origin audit returned $rc expected $expected";cat "$w/error" "$w/out";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/out" || exit 1
}
default_run 0
rc=0
PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo '' --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || { echo "FAIL: explicitly empty repository returned $rc expected usage error";exit 1; }
git -C "$r" config --local --replace-all remote.origin.url git@alias:Mavergreen/demo.git
rm "$w/args" "$FLEET_TEST_ENTERED"
default_run 2
[ ! -e "$FLEET_TEST_ENTERED" ] || { echo 'FAIL: unknown origin entered credential-bearing provider';exit 1; }
[ ! -e "$w/args" ] || { echo 'FAIL: unknown origin reached Fleet';exit 1; }
git -C "$r" config --local --replace-all remote.origin.url https://github.com/Mavergreen/demo.git
run() {
 expected=$1;shift;rc=0
 PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo "$repo" --format records "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: Fleet $scenario returned $rc expected $expected";cat "$w/error" "$w/out";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/out" || { echo "FAIL: Fleet $scenario published no complete native verdict";exit 1; }
}
# spec: scripts/policy/fleet-bridge.sh -- a selected repository may fill a missing origin, but a known conflicting origin must stop before Fleet.
scenario=explicit-origin-conflict
git -C "$r" remote set-url origin https://github.com/Mavergreen/other.git
rm -f "$FLEET_TEST_ENTERED"
run 2
[ ! -e "$FLEET_TEST_ENTERED" ] || { echo 'FAIL: conflicting explicit origin reached Fleet';exit 1; }
grep -Fq 'explicit repository disagrees with the checkout GitHub origin' "$w/error"
scenario=explicit-origin-caseless
git -C "$r" remote set-url origin https://github.com/mavergreen/DEMO.git
run 0
scenario=explicit-origin-unrecognized
git -C "$r" remote set-url origin git@alias:Mavergreen/demo.git
run 0
scenario=explicit-origin-changed
git -C "$r" remote set-url origin https://github.com/Mavergreen/demo.git
FLEET_TEST_ORIGIN=https://github.com/Mavergreen/other.git;export FLEET_TEST_ORIGIN
run 2
grep -Fq 'origin identity changed during audit' "$w/error"
unset FLEET_TEST_ORIGIN
git -C "$r" remote set-url origin https://github.com/Mavergreen/demo.git
scenario=partial-repository-root
whole_root=$r;r=$r/component
rm -f "$FLEET_TEST_ENTERED"
run 2
[ ! -e "$FLEET_TEST_ENTERED" ] || { echo 'FAIL: partial repository entered credential-bearing provider';exit 1; }
r=$whole_root
make_report
variant() {
 scenario=$1
 awk -v scenario="$scenario" '
  function extra(key,unknown, q,p,first) {
   q=sprintf("%c",34);p=q key q ":[[][{][^}]*[}]"
   if(!match($0,p))return
   first=substr($0,RSTART,RLENGTH);first=substr(first,index(first,"[")+1)
   if(unknown)sub(q "rule" q ":" q "[^" q "]*" q,q "rule" q ":" q "unknown-rule" q,first)
   sub(q key q ":[[]",q key q ":[" first ",")
  }
  {
   if(scenario=="duplicate-capability")extra("capabilities",0)
   if(scenario=="duplicate-verdict")extra("verdicts",0)
   if(scenario=="unknown-capability-subject")extra("capabilities",1)
   if(scenario=="unknown-verdict-subject")extra("verdicts",1)
   if(scenario=="unknown-capability-field")sub(/"capabilities":\[\{/,"\"capabilities\":[{\"unknown\":true,")
   if(scenario=="unknown-verdict-field")sub(/"verdicts":\[\{/,"\"verdicts\":[{\"unknown\":true,")
   if(scenario=="unknown-principal-field")sub(/"principal":\{/,"\"principal\":{\"unknown\":true,")
   if(scenario=="fail")sub(/"status":"pass"/,"\"status\":\"fail\"")
   if(scenario=="blocked") {sub(/"complete":true/,"\"complete\":false");sub(/"status":"pass"/,"\"status\":\"blocked\"")}
   if(scenario=="pending-all-pass")sub(/"pending_interaction":\[\]/,"\"pending_interaction\":[{\"provider\":\"interaction\"}]")
   if(scenario=="manual-fail") {sub(/"status":"pass"/,"\"status\":\"fail\"");sub(/"pending_interaction":\[\]/,"\"pending_interaction\":[{\"provider\":\"interaction\"}]")}
   if(scenario=="stale")gsub(/20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z/,"2001-01-01T00:00:00Z")
   if(scenario=="wrong-schema")sub(/fleet\/v1/,"fleet/v99")
   if(scenario=="wrong-command")sub(/"command":"configure"/,"\"command\":\"apply\"")
   if(scenario=="wrong-policy")sub(/"policy_version":"[a-f0-9]+"/,"\"policy_version\":\"wrong\"")
   if(scenario=="wrong-source")sub(/"source_digest":"[a-f0-9]+"/,"\"source_digest\":\"wrong\"")
   if(scenario=="wrong-revision")sub(/"source_revision":"[a-f0-9]+"/,"\"source_revision\":\"wrong\"")
   if(scenario=="wrong-repo")gsub(/Mavergreen\/demo/,"Mavergreen/other")
   if(scenario=="empty-verdicts")sub(/"verdicts":\[[^]]*\]/,"\"verdicts\":[]")
   if(scenario=="missing-verdict")sub(/"verdicts":\[\{[^}]*\},/,"\"verdicts\":[")
   if(scenario=="missing-capability")sub(/"capabilities":\[\{[^}]*\},/,"\"capabilities\":[")
   if(scenario=="null-capabilities")sub(/"capabilities":\[[^]]*\]/,"\"capabilities\":null")
   if(scenario=="writes")sub(/"results":\[\]/,"\"results\":[{\"verified\":true}]")
   if(scenario=="unknown-field")sub(/"schema":/,"\"unknown\":true,\"schema\":")
   if(scenario=="incomplete")sub(/"complete":true/,"\"complete\":false")
   print
  }' "$w/good-report" > "$w/report.json"
}
# spec: scripts/policy/fleet-bridge.sh -- provider frame mutations exercise the bridge directly; entry-point composition is covered by the successful, source-change and self-selected cases.
run_invalid_provider() {
 rc=0
 rm -f "$w/out"
 PATH="$w/host-bin:$PATH" sh "$scripts/policy/fleet-bridge.sh" --root "$r" --repo "$repo" --out "$w/out" > /dev/null 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: Fleet $scenario returned $rc expected 2";cat "$w/error" "$w/out";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/out" || { echo "FAIL: Fleet $scenario published no complete native verdict";exit 1; }
}
for scenario in duplicate-capability duplicate-verdict unknown-capability-subject unknown-verdict-subject unknown-capability-field unknown-verdict-field unknown-principal-field pending-all-pass stale wrong-schema wrong-command wrong-policy wrong-source wrong-revision wrong-repo empty-verdicts missing-verdict missing-capability null-capabilities writes unknown-field incomplete;do
 variant "$scenario"
 FLEET_TEST_STATUS=0
 [ "$scenario" != pending-all-pass ] || FLEET_TEST_STATUS=1
 export FLEET_TEST_STATUS
 run_invalid_provider
done
for scenario in fail manual-fail blocked;do
 variant "$scenario";FLEET_TEST_STATUS=1;export FLEET_TEST_STATUS
 expected=1;[ "$scenario" != blocked ] || expected=2
 run "$expected"
done
scenario=contradictory-exit;cp "$w/good-report" "$w/report.json";FLEET_TEST_STATUS=1;run 2
scenario=truncated;sed '$s/.$//' "$w/good-report" > "$w/report.json";FLEET_TEST_STATUS=0;run 2
scenario=nul;cp "$w/good-report" "$w/report.json";printf '\000' >> "$w/report.json";run 2
scenario=changed-source;cp "$w/good-report" "$w/report.json";cp -p "$r/INGREDIENTS.md" "$w/ingredients-saved"
FLEET_TEST_MUTATE=$r/INGREDIENTS.md;export FLEET_TEST_MUTATE;run 2;unset FLEET_TEST_MUTATE
cp -p "$w/ingredients-saved" "$r/INGREDIENTS.md"
# spec: scripts/policy/remote.sh -- the profile topic exception is complete even when topic metadata cannot be read.
repo=Mavergreen/.github
git -C "$r" config --local --replace-all remote.origin.url https://github.com/Mavergreen/.github.git
make_report
FLEET_TEST_STATUS=0;export FLEET_TEST_STATUS
default_run 0
awk -F '\t' '
 BEGIN {
   n=split("github-topics repository-family-topics repository-kind-topic repository-topic-validity repository-topics-exemption repository-subject-topics", names, " ")
   for(i=1;i<=n;i++)expected[names[i]]=1
 }
 $1=="result" && $3=="not-applicable" {count++}
 $1=="result" && $4=="Mavergreen/.github" && ($2 in expected) {
   if($3!="not-applicable" || seen[$2]++)bad=1
 }
 $1=="summary" {reported=$9;summaries++}
 END{
   for(rule in expected)if(seen[rule]!=1)bad=1
   exit (bad || summaries!=1 || reported!=count)
 }
' "$w/out" || { echo 'FAIL: organization profile topic verdicts or summary lost';exit 1; }
repo=Mavergreen/shipyard
scenario=self-selected-policy
r=$w/self-product
# spec: tests/policy-self-check-test.sh -- use the full frozen Shipyard source and history for the runner selected from its own candidate tree.
source_head=$(git -C "$here" rev-parse --verify HEAD)
git clone --quiet --no-checkout --no-local "$here" "$r"
git -C "$r" checkout --quiet --detach "$source_head"
git -C "$r" remote set-url origin https://github.com/Mavergreen/shipyard.git
# spec: scripts/policy/fleet-bridge.sh -- the selected source or installed runner must come from the copied candidate tree.
mv "$r/scripts" "$w/source-scripts"
cp -pR "$scripts" "$r/scripts"
git -C "$r" add --all
git -C "$r" -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit --allow-empty -qm self-check
scripts=$(CDPATH='' cd "$r/scripts" && pwd -P)
make_report
FLEET_TEST_STATUS=0
run 0
awk -F '\t' '$1=="result" && $2=="registry-no-new-cross" && $3=="pass" {verified++} END{exit verified!=1}' "$w/out" || {
 echo 'FAIL: the self-selected policy did not verify the copied registry history';cat "$w/out";exit 1;
}
printf 'PASS: policy-fleet-bridge\n'

