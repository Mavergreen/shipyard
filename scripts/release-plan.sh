#!/bin/sh
# platform: host-agnostic
# usage: release-plan.sh --root ROOT --context FILE --out NEW_PLAN [--require-repository-origin]
# spec: tests/release-plan-test.sh -- pure, source-bound release decisions and prerequisite requests.
# spec: tests/release-plan-test.sh -- Context release rows are explicit planning observations, never credentials or execution authority. A Fleet producer/runtime attestation must independently establish their authority before execution.

set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
P=$SELF/policy
root=;context=;out=;require_repository_origin=no
while [ $# -gt 0 ];do
 if [ "$1" = --require-repository-origin ];then
  [ "$require_repository_origin" = no ] || exit 2
  require_repository_origin=yes
  shift
  continue
 fi
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--context)context=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$context" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/release-plan.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
fail() { printf 'release-plan: %s\n' "$1" >&2;exit 2; }
cp "$context" "$w/context"
tr -d '\000' < "$w/context" > "$w/no-nul";cmp -s "$w/context" "$w/no-nul" || fail 'NUL in context'
awk -F '\t' -f "$P/github-repository.awk" -f - "$w/context" <<'AWK' || fail 'invalid or incomplete release context'
 function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-release-context/v1")bad=1;next}
 {if(done)bad=1
  if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next};n++
  if($1=="identity") {
   if(NF!=3 || seen[$2]++)bad=1
   if($2=="product") {if($3!~/^[a-z0-9][a-z0-9-]*$/)bad=1}
   else if($2=="repository") {if(!github_repository_valid($3))bad=1}
   else if($2=="model") {if($3!~/^(auto-cut|deliberate)$/)bad=1}
   else if($2=="event") {if($3!~/^(push|pull_request|workflow_dispatch|repository_dispatch|schedule)$/)bad=1}
   else if($2=="ref") {if($3!~/^refs\/[A-Za-z0-9._\/-]+$/)bad=1}
   else if($2~/^(local-release|reconcile|package|modern-smoke|releases-complete)$/) {if($3!~/^(true|false)$/)bad=1}
   else bad=1
  } else if($1=="release" || $1=="release-body") {
   if(NF!=3 || $2!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || tags[$2]++)bad=1
   if($1=="release" && $3!~/^[A-Za-z0-9:._+-]+$/)bad=1
   if($1=="release-body" && !field($3))bad=1
  } else bad=1
 }
 END {split("product repository model event ref local-release reconcile package modern-smoke releases-complete",keys," ");for(i=1;i<=10;i++)if(seen[keys[i]]!=1)bad=1;if(!done)bad=1;exit bad ? 2 : 0}
AWK
value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/context"; }
product=$(value product);repository=$(value repository);model=$(value model);event=$(value event);ref=$(value ref)
if [ "$require_repository_origin" = yes ];then
 evidence_root=$root
 . "$P/test-evidence-library.sh"
 evidence_prepare_path || fail 'trusted Git tools are unavailable'
fi
# spec: tests/release-plan-test.sh -- explicit strict planning checks the whole Git root and literal origin before publishing the plan.
check_repository_origin() {
 [ "$require_repository_origin" = yes ] || return 0
 sh "$P/repository-root.sh" "$root" > /dev/null || fail 'repository origin binding requires the complete Git root'
 observed_repository=$(sh "$P/git-read.sh" "$root" github-repository) ||
  fail 'repository origin binding requires one literal supported GitHub origin'
 awk -v planned="$repository" -v observed="$observed_repository" 'BEGIN {exit tolower(planned)!=tolower(observed)}' ||
  fail 'GitHub origin does not match the planned repository'
}
check_repository_origin
local_release=$(value local-release);reconcile=$(value reconcile);package=$(value package);modern=$(value modern-smoke)
[ "$reconcile" = false ] || [ "$event" = workflow_dispatch ] || fail 'reconcile requires workflow_dispatch'
version_local=$local_release
[ "$reconcile" = false ] || version_local=true
sh "$P/snapshot.sh" --root "$root" --out "$w/source" || exit 2
port_publish_policy=
# spec: tests/policy-scaffold-plan-test.sh -- owned scaffold parameters constrain context; editable version seeds remain native version inputs.
if [ -e "$root/.shipyard-scaffold.tsv" ] || [ -L "$root/.shipyard-scaffold.tsv" ] || awk -F '\t' '$1=="subject" && $2==".shipyard-scaffold.tsv" {found=1} END{exit !found}' "$w/source";then
 sh "$P/freeze-input.sh" "$root" "$w/source" .shipyard-scaffold.tsv "$w/scaffold-input" || fail 'scaffold manifest must be unchanged regular tracked source'
 tr -d '\000' < "$w/scaffold-input" > "$w/scaffold-no-nul"
 cmp -s "$w/scaffold-input" "$w/scaffold-no-nul" || fail 'NUL in scaffold manifest'
 SCAFFOLD_MODE=manifest awk -f "$P/scaffold-line.awk" -f "$P/scaffold-facts.awk" "$w/scaffold-input" > "$w/scaffold" || fail 'invalid scaffold manifest'
 scaffold_value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/scaffold"; }
 [ "$product" = "$(scaffold_value short)" ] || fail 'context product differs from scaffold short name'
 [ "$model" = "$(scaffold_value release-model)" ] || fail 'context release model differs from scaffold model'
 scaffold_repository=$(scaffold_value repository)
 if [ -n "$scaffold_repository" ];then
  [ "$repository" = "$scaffold_repository" ] || fail 'context repository differs from the declared scaffold line'
  sh "$SELF/shipyard-scaffold.sh" --line-bindings "$root" --snapshot "$w/source" > "$w/line-binding" ||
   fail 'scaffold line does not agree with current source'
 fi
 case "$(scaffold_value kind):$package" in
  no-pkg:true)fail 'no-pkg scaffold cannot request a package';;
  shared-port:true)fail 'source-only scaffold cannot request a package';;
 esac
 if [ "$(scaffold_value kind)" = shared-port ];then
  port_publish_policy=main-dispatch
  [ "$repository" = "Mavergreen/$product" ] || fail 'context repository differs from the declared shared port'
 fi
fi
sh "$P/release-inputs.sh" --root "$root" --snapshot "$w/source" --product "$product" --event "$event" --local-release "$version_local" --out "$w/version-facts" || exit 2
fact() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/version-facts"; }
version=$(fact release-version);mode=$(fact version-mode);release=$(fact release);scheme=$(fact scheme)
# spec: tests/shipyard-scaffold-test.sh -- bind the shared-port prediction to the tracked version producer and publisher.
if [ -n "$port_publish_policy" ];then
 sh "$P/workflow/linux-gates.sh" --contract version-linux-gate --root "$root" --snapshot "$w/source" --out "$w/port-version-gate" ||
  fail 'shared-port release workflow does not prove the declared version and publishing route'
 awk -F '\t' -v policy="$port_publish_policy" -v product="$product" '
  $1=="identity" && $2=="version-publish-policy" && $3==policy {model++}
  $1=="identity" && $2=="version-publish-product" && $3==product {producer++}
  $1=="result" && $2=="version-linux-gate" && $3=="pass" && $4==".github/workflows/release.yml:publish" {publisher++}
  END{exit !(model==1 && producer==1 && publisher==1)}
 ' "$w/port-version-gate" || fail 'shared-port release workflow must publish via the main dispatch and checked version'
 sh "$P/freeze-input.sh" "$root" "$w/source" .github/workflows/release.yml "$w/port-workflow.yml" ||
  fail 'shared-port release workflow source is unavailable'
 sh "$P/workflow/model.sh" read "$w/port-workflow.yml" --out "$w/port-workflow" ||
  fail 'shared-port release workflow model is unsupported'
 awk -F '\t' -v product="$product" '
  $1=="scalar" && $2=="$/jobs/publish/with/product" && $3=="string" && $4==product {target++}
  $1=="scalar" && $2=="$/jobs/publish/with/release-mode" && $3=="string" {
   gsub(/[ \t]/,"",$4);if($4=="${{needs.version-check.outputs.mode}}")mode++
  }
  END{exit !(mode==1 && target==1)}
 ' "$w/port-workflow" || fail 'shared-port release workflow must pass the checked release mode to the publisher'
 sh "$P/workflow/source-port-version.sh" "$root" "$w/source" "$w/port-workflow.yml" "$w/port-workflow" "$product" ||
  fail 'shared-port release workflow must pass the single checked tag to the source archive and release notes'
 sh "$P/workflow/model.sh" applicable --model "$w/port-workflow" --event workflow_dispatch \
  --ref refs/heads/main --default-ref refs/heads/main > "$w/port-applicable" ||
  fail 'shared-port release workflow dispatch applicability cannot be verified'
 awk -F '\t' '$1=="applicable" && $2=="yes" {n++} END{exit n!=1}' "$w/port-applicable" ||
  fail 'shared-port release workflow does not accept a main dispatch'
fi
# spec: tests/release-plan-test.sh -- Freeze state inputs as data. The existing shared renderer remains the state/digest authority.
mkdir "$w/state"
sh "$P/freeze-input.sh" "$root" "$w/source" INGREDIENTS.md "$w/state/INGREDIENTS.md" || exit 2
sh "$SELF/declared-state.sh" "$w/state" > "$w/declarations" || exit 2
counter_revision=
# spec: scripts/policy/workflow/main-publish-prediction.sh -- Shipyard's counter release uses its observed shipping gate and carries no declared state.
if [ "$scheme:$product" = counter:shipyard ] &&
   [ "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" = mavergreen/shipyard ];then
 [ "$model:$event:$ref:$local_release:$reconcile:$package" = auto-cut:push:refs/heads/main:false:false:true ] ||
  fail 'the Shipyard counter plan requires an automatic main push with a package'
 [ ! -s "$w/declarations" ] || fail 'the Shipyard counter plan conflicts with declared state'
 require_repository_origin=yes
 evidence_root=$root
 . "$P/test-evidence-library.sh"
 evidence_prepare_path || fail 'trusted Git tools are unavailable'
 check_repository_origin
 counter_revision=$(sh "$P/git-read.sh" "$root" rev-parse --verify HEAD) || fail 'counter source revision is unavailable'
 sh "$P/committed-source.sh" --root "$root" --snapshot "$w/source" --revision "$counter_revision" ||
  fail 'counter source must match the committed checkout'
 counter_refs=$(fact git-refs-sha256)
 prediction=$(sh "$P/workflow/main-publish-prediction.sh" "$root" "$w/source" "$counter_revision" "$repository" '' '' "$counter_refs") ||
  fail 'the tracked counter workflow could not verify the main push decision'
 case "$prediction" in
  'counter yes')publish=yes;reason=counter-shipping;;
  'counter no')publish=no;reason=counter-nonshipping;;
  *)fail 'the tracked counter workflow did not return a shipping decision';;
 esac
 case "$version" in v[0-9]*)version=${version#v};;*)fail 'counter version must have the canonical v prefix';;esac
 digest=-
else
 [ -s "$w/declarations" ] || fail 'a release plan requires declared state'
 sh "$SELF/versioning.sh" --root "$w/state" --product "$product" > "$w/versioning" || exit 2
 upfile=$(cut -f2 "$w/versioning");[ -n "$upfile" ] || upfile=UPSTREAM_VERSION
 tab=$(printf '\t')
 while IFS="$tab" read -r name spec;do
  path=${spec%%:*}
  # spec: tests/release-plan-test.sh -- Derived-pin bindings require the prepared-source adapter; never execute a derivation hook here.
  [ "$name" != upstream ] || [ "$spec" = "$upfile" ] || fail 'derived upstream state requires a prepared-source binding'
  case "$path" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*)fail 'unsafe declared state path';;esac
  [ ! -e "$w/state/$path" ] || continue
  mkdir -p "$w/state/$(dirname "$path")"
  encoded=$(printf '%s' "$path" | sh "$P/format.sh" encode)
  sh "$P/freeze-input.sh" "$root" "$w/source" "$encoded" "$w/state/$path" --allow-candidate || fail 'declared state input is unavailable'
 done < "$w/declarations"
 digest=$(env -i PATH="$PATH" LC_ALL=C MAVERICKS_UPSTREAM_FILE="$upfile" sh "$SELF/release-state.sh" --root "$w/state") || fail 'declared state could not be computed'
 publish=no;reason=feedback-only
 case "$event" in
  workflow_dispatch)
   if [ -z "$port_publish_policy" ] || [ "$ref" = refs/heads/main ];then
    publish=yes;reason=explicit-dispatch
   fi;;
  push)if [ "$ref" = refs/heads/main ] && [ "$model" = auto-cut ];then
   [ "$scheme" = port ] || fail 'auto-cut requires an existing port RELEASE decision'
   if [ "$release" = yes ];then publish=yes;reason=new-upstream;else reason=existing-upstream;fi
  fi;;
 esac
 # spec: tests/release-plan-test.sh -- Human local release stays ungated. Automated reconcile must still test declared state.
 if [ "$publish" = yes ] && { [ "$local_release" != true ] || [ "$reconcile" = true ]; };then
  if [ "$(value releases-complete)" != true ];then publish=blocked;reason=release-observation-unavailable
  else
   . "$SELF/lib.sh"
   awk -F '\t' '$1=="release" || $1=="release-body" {print}' "$w/context" > "$w/release-rows"
   : > "$w/releases"
   while IFS="$tab" read -r record tag payload;do
    if [ "$record" = release-body ];then
     printf '%s' "$payload" | sh "$P/format.sh" decode > "$w/release-body" || fail 'malformed release body encoding'
     marker=$(state_marker < "$w/release-body") || fail 'release marker could not be read'
    else marker=$payload;[ "$marker" != - ] || marker=;fi
    printf '%s\t%s\n' "$tag" "$marker" >> "$w/releases"
   done < "$w/release-rows"
   decision=$(env -i PATH="$PATH" LC_ALL=C MAVERICKS_RELEASES="$(cat "$w/releases")" sh "$SELF/release-needed.sh" --digest "$digest" --version "$version") || fail 'release state decision failed'
   case "$decision" in
    PUBLISH);;
    SKIP=already-released/*)publish=no;reason=already-released;;
    SKIP=unreadable-marker/*)publish=blocked;reason=unreadable-marker;;
    *)fail 'release state authority returned an unsupported decision';;
   esac
  fi
 fi
fi
sh "$P/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/source" "$w/after" || fail 'source changed during planning'
sha() { shasum -a 256 < "$1" > "$w/hash";read -r sum rest < "$w/hash";printf '%s' "$sum"; }
printf 'schema\tshipyard-release-plan/v1\n' > "$w/plan"
identity() { printf 'identity\t%s\t%s\n' "$1" "$2" >> "$w/plan"; }
identity product "$product";identity repository "$repository";identity model "$model"
identity source-snapshot-sha256 "$(sha "$w/source")";identity context-sha256 "$(sha "$w/context")"
identity version-facts-sha256 "$(sha "$w/version-facts")";identity state "$digest"
identity helper-tree-sha256 "$(fact helper-tree-sha256)";identity policy-code-sha256 "$(fact policy-code-sha256)"
identity version "$version";identity mode "$mode";identity publish "$publish";identity reason "$reason"
identity execution-authority none
stage() { printf 'stage\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$w/plan"; }
stage source required - success
stage build required source success
stage portable-tests required build success
stage artifact required build success
stage runtime required artifact success
late=skipped;[ "$publish" != yes ] || late=required
stage notes "$late" build success
state_stage=$late;state_need=,state
if [ "$digest" = - ];then state_stage=skipped;state_need=;fi
stage state "$state_stage" notes success
stage sign "$late" "artifact$state_need" success
# spec: tests/release-plan-test.sh -- The security scan follows every signing attempt, including a failed attempt.
stage scan "$late" sign after-attempt
smoke=skipped;[ "$publish:$modern" != yes:true ] || smoke=required
stage modern-smoke "$smoke" sign success
# spec: tests/release-plan-test.sh -- signing generates late release assets; publication requires a new complete inventory after assembly.
stage final-artifacts "$late" "sign,notes$state_need" success
prereqs="portable-tests,artifact,runtime,notes$state_need,sign,scan,final-artifacts"
[ "$smoke" != required ] || prereqs=$prereqs,modern-smoke
stage publish "$late" "$prereqs" success
identity package "$package";identity modern-smoke "$modern"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/plan")" >> "$w/plan"
sh "$P/release-plan-format.sh" "$w/plan" || fail 'invalid generated plan'
[ "$(fact helper-tree-sha256)" = "$(sh "$P/helper-digest.sh")" ] && [ "$(fact policy-code-sha256)" = "$(sh "$P/code-digest.sh")" ] || fail 'trusted implementation changed during planning'
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/plan" "$pending"
check_repository_origin
if [ -n "$counter_revision" ];then
 [ "$counter_revision" = "$(sh "$P/git-read.sh" "$root" rev-parse --verify HEAD)" ] ||
  fail 'counter commit changed during planning'
 sh "$P/git-read.sh" "$root" version-refs > "$w/final-refs" ||
  fail 'counter release refs could not be rechecked'
 [ "$counter_refs" = "$(sha "$w/final-refs")" ] || fail 'counter release refs changed during planning'
fi
ln "$pending" "$out" || exit 2
rm -f "$pending";pending=
