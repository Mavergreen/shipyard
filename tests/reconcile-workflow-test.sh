#!/bin/sh
# platform: host-agnostic
# spec: .github/workflows/reconcile.yml -- extract the authored state step and exercise release discovery with fake providers.
set -eu
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
policy=$root/scripts/policy
workflow=$root/.github/workflows/reconcile.yml
w=$(mktemp -d "${TMPDIR:-/tmp}/reconcile-workflow.XXXXXX")
trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

sh "$policy/workflow/model.sh" read "$workflow" --out "$w/model"
sh "$policy/structured/bind-source.sh" "$w/model" "$workflow" yaml
# spec: .github/workflows/reconcile.yml -- the backstop reads the declared main state and can dispatch its release.
awk -F '\t' '
 function require(ok,message) {if(!ok){print "FAIL: " message > "/dev/stderr";bad=1}}
 function string(key,want) {return type[key]=="string" && value[key]==want}
 $1~/^(scalar|map|list)$/ {kind[$2]=$1;type[$2]=$3;value[$2]=$4}
 $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/id$/ && $3=="string" && $4=="state" {
   state=$2;sub(/\/id$/,"",state);states++
 }
 $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ && $3=="string" && $4~/^actions\/checkout@/ {
   step=$2;sub(/\/uses$/,"",step);checkouts[++count]=step
 }
 END {
   inputs="$/on/workflow_call/inputs/"
   require(kind["$/on/workflow_call"]=="map","reconcile must be a reusable workflow")
   require(string(inputs "release-workflow/default","release.yml"),"release-workflow must default to release.yml")
   require(string(inputs "dispatch-field/default","local_release=true"),"dispatch-field must match the repackage workflow")
   require(string(inputs "upstream-file/default",""),"upstream-file must default to an empty override")
   require(states==1 && type[state "/run"]=="string","reconcile needs one literal state step")
   require(string(state "/env/MAVERICKS_UPSTREAM_FILE","${{ inputs.upstream-file }}"),"the state step must pass the upstream override to both readers")
   require(string("$/permissions/actions","write"),"reconcile needs permission to dispatch Actions")
   require(string("$/permissions/contents","read"),"reconcile may only read repository contents")
   for(key in kind)
     if(key~/^[$]\/jobs\/[^\/]+\/runs-on(\/[0-9]+)?$/)
       require(tolower(value[key])!~/macos/,"the backstop must stay off hosted macOS: " key)
   for(i=1;i<=count;i++)if(string(checkouts[i] "/with/ref","main"))main=1
   require(main,"reconcile must check out main")
   if(bad)exit 1
   print value[state "/run"]
 }' "$w/model" > "$w/state-encoded"
sh "$policy/format.sh" decode < "$w/state-encoded" > "$w/state.sh"
# spec: .github/workflows/reconcile.yml -- retain the tracked derivation guard and the version command's exit.
awk '
 /git ls-files --error-unmatch build\/derive-upstream-version[.]sh/ && !guard {guard=NR}
 /sh build\/derive-upstream-version[.]sh/ && !derive {derive=NR}
 /SHIPYARD_SCRIPTS\/version[.]sh/ && !version {version=NR;pipe=index($0,"|")}
 END{exit !(guard>0 && derive>guard && version>derive && !pipe)}
' "$w/state.sh" || fail 'the tracked derivation must precede a checked version command'
grep -Fq 'SHIPYARD_SCRIPTS/release-state.sh' "$w/state.sh" || fail 'the state step must render the release digest'
grep -Fq 'SHIPYARD_SCRIPTS/release-needed.sh' "$workflow" || fail 'the workflow must check whether the declared release is needed'
if grep -Fq 'SHIPYARD_SCRIPTS/release-state-record.sh' "$workflow";then
  fail 'the nightly backstop may not write a release digest'
fi
printf '%s\n' 'ok: reconcile.yml'

mkdir "$w/scripts"
cat > "$w/scripts/release-state.sh" <<'SCRIPT'
#!/bin/sh
printf 'v1:sha256:%064d\n' 0
SCRIPT
cat > "$w/scripts/version.sh" <<'SCRIPT'
#!/bin/sh
set -eu
[ -f UPSTREAM_VERSION ] || { echo 'version.sh: no UPSTREAM_VERSION' >&2; exit 1; }
upstream=$(cat UPSTREAM_VERSION)
printf 'FULL=%s-mavericks.1\nTAG=%s-mavericks.1\nRELEASE=no\n' "$upstream" "$upstream"
SCRIPT
# spec: .github/workflows/reconcile.yml -- run its decoded shell body with controlled Git and output files.
simulate() (
  case_root="$w/$1"
  mkdir -p "$case_root/build" && cd "$case_root" && git init -q || exit 1
  printf '#!/bin/sh\nset -eu\nprintf "v1.0.421\\n" > UPSTREAM_VERSION\n' > build/derive-upstream-version.sh || exit 1
  if [ "$1" = tracked ];then git add build/derive-upstream-version.sh || exit 1;fi
  : > "$case_root/outputs.tsv" || exit 1
  SHIPYARD_SCRIPTS="$w/scripts" GITHUB_OUTPUT="$case_root/outputs.tsv" MAVERICKS_UPSTREAM_FILE='' sh "$w/state.sh"
)
simulate tracked > "$w/tracked.log" 2>&1 || { cat "$w/tracked.log" >&2; fail 'a tracked derive script must work on a fresh checkout'; }
grep -qx 'version=v1.0.421-mavericks.1' "$w/tracked/outputs.tsv" || fail 'the state step did not emit the derived version'
if simulate untracked > "$w/untracked.log" 2>&1;then
  fail 'the state step swallowed the missing upstream failure'
fi
grep -Fq 'version.sh: no UPSTREAM_VERSION' "$w/untracked.log" || { cat "$w/untracked.log" >&2; fail 'the state step failed for an unrelated reason'; }
[ ! -s "$w/untracked/outputs.tsv" ] || fail 'the failed state step exposed release outputs'
printf '%s\n' 'ok: state step simulation (tracked derive runs before version.sh; version.sh failure propagates)' 'PASS: reconcile-workflow'
