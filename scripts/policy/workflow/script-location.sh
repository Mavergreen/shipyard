#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-script-location-test.sh -- bind frozen workflow helper invocations to their actual shared location.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
root=;out=;snapshot=;rule=script-location
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--out)out=$2;;--snapshot)snapshot=$2;;--contract)rule=$2;;*)exit 2;;esac
 shift 2
done
case "$rule" in
 script-location)lexer=script-location;;
 shared-publisher-only)lexer=publisher-source;;
 key-bridge)lexer=signing-source;;
 *)exit 2;;
esac
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-script-location.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
. "$SELF/freeze-source-set.sh"
tab=$(printf '\t')
: > "$w/results"
: > "$w/publisher-routes"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$rule" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
trusted_locator() {
 locator=$(awk '
  {line=$0;sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)}
  line=="" || line~/^#/ || line~/^set -e(u)?$/ {next}
  line==". \"$(dirname \"$0\")/msc.sh\"" {print "@sibling";exit}
  line~/^[.][ \t]+(([.]\/)?(build\/)?msc[.]sh|"([.]\/)?(build\/)?msc[.]sh")$/ {
   sub(/^[.][ \t]+/,"",line);gsub(/"/,"",line);sub(/^[.]\//,"",line);print line
  }
  {exit}
 ' "$1")
 case "$locator" in
  @sibling)
   case "$1" in "$w/staged/"*)locator="${1%/*}/msc.sh";;*)return 1;;esac;;
  '')return 1;;
  *)locator="$w/staged/$locator";;
 esac
 [ -f "$locator" ]
}
trace() (
 script=$1;source_label=$2;checkout=$3;provider=$4;depth=$5;visited=$6
 if [ "$depth" -ge 32 ];then
  result blocked "$source_label" 'the source-bound wrapper chain exceeds the supported depth' 'use the installed shared helper or the canonical locator directly'
  exit 0
 fi
 scope=$(printf '%s\t%s' "$script" "$provider")
 if grep -qxF "$scope" "$visited";then exit 0;fi
 printf '%s\n' "$scope" >> "$visited"
 if [ "$provider" = unbound ] && [ "$checkout" = 1 ] && trusted_locator "$script";then
  if cmp -s "$locator" "$SELF/../templates/msc.sh";then provider=locator
  else provider=drifted;fi
 fi
 calls=$w/calls-$depth
 awk -v check="$lexer" -f "$SELF/../host-tools.awk" "$script" > "$calls" || exit 2
 if awk -F '\t' '$2=="@cwd" {moved=1} END{exit !moved}' "$calls";then checkout=0;fi
 while IFS="$tab" read -r line operation path;do
  subject=$source_label:$line
  case "$operation" in
   @key-bridge-documented)
    result pass "$subject" 'the authored hard key switch supplies a literal public reason' -;;
   @key-bridge-missing)
    result fail "$subject" 'the authored hard key switch has no single public reason' 'supply one literal --key-change-reason with --allow-key-change';;
   @key-bridge-unresolved)
    result blocked "$subject" 'the signing options or hard-switch reason are not resolved in the authored call' 'supply explicit signing options and a literal public reason for a hard switch';;
   @publish)
    result fail "$subject" "authored shell uses $path to publish a release" 'call the shared publish-release workflow';;
   @opaque)
    result blocked "$subject" 'the workflow runs shell text whose publication commands cannot be resolved' 'invoke tracked shell source or call the shared publisher directly';;
   @cwd);;
   @location-override)provider=overridden;;
   @absolute-helper)
    result fail "$subject" 'the workflow hardcodes the installed Shipyard scripts directory' 'invoke the helper through SHIPYARD_SCRIPTS supplied by the shared installer';;
   @installed-helper)
    case "$provider" in
     installed)result pass "$subject" 'the same job has the required shared install export' -;;
     locator)result pass "$subject" 'the shell sources the tracked canonical Shipyard locator before invoking the helper' -;;
     drifted)result fail "$subject" 'the invoked locator differs from the canonical shared Shipyard source' 'copy the selected shared msc.sh template byte for byte';;
     overridden)result fail "$subject" 'an authored workflow environment replaces the shared Shipyard scripts export' 'use the export from the required shared installer';;
     unsupported)result blocked "$subject" 'the shell cannot prove the shared script location' 'use a supported shell and the shared install export';;
     *)
      if [ "$depth" = 0 ];then
       result fail "$subject" 'the helper has no verified installed export or canonical locator at its call site' 'require the shared install action before invoking the helper or source the canonical locator'
      else
       result blocked "$subject" 'a helper in the tracked wrapper lacks a resolved location or branch binding' 'bind the wrapper to the installed export or a directly sourced canonical locator'
      fi;;

    esac;;
   @exec|@shell)
    if [ -f "$w/staged/$path" ];then
     if [ "$checkout" = 1 ];then
      trace "$w/staged/$path" "$source_label/$path" "$checkout" "$provider" "$((depth+1))" "$visited" || exit 2
     elif [ "$rule" = key-bridge ];then
      if grep -q -e '--allow-key-change' "$w/staged/$path";then
       result blocked "$subject" 'a wrapper naming a hard key switch has no bound checkout' 'bind the wrapper to the verified checkout or document the hard switch in the workflow'
      fi
     elif [ "$rule" = shared-publisher-only ] || [ "$provider" != installed ];then
      result blocked "$subject" 'the local wrapper cannot be bound to the selected checkout directory' 'use a direct shared helper or keep script invocation in the verified checkout'
     fi
    fi;;
   *)exit 2;;
  esac
 done < "$calls"
)
publisher_authority() {
 [ "$canonical_root" = 1 ] && [ "$path" = .github/workflows/publish-release.yml ] || return 1
 case "${publisher_proof-}" in pass)return 0;;fail)return 1;;esac
 publisher_proof=fail
 for contract in version-rechecked existing-tag-refused release-assets-complete release-token-scoped-tag;do
  sh "$SELF/workflow/publisher-retry.sh" --contract "$contract" --workflow "$w/staged/$path" --out "$w/$contract.report" || return 1
  awk -F '\t' -v id="$contract" '$1=="result" && $2==id && $3=="pass" {pass=1} END{exit !pass}' "$w/$contract.report" || return 1
 done
 publisher_proof=pass
}
publisher_uses() {
 awk -f "$SELF/structured/json-library.awk" -f "$SELF/workflow/expressions.awk" -f "$SELF/workflow/publisher-source-model.awk" "$w/model" > "$w/uses" || return 2
 while IFS="$tab" read -r kind operand reference;do
  location=$(printf '%s' "$operand" | sh "$SELF/format.sh" decode) || return 2
  subject=$path:$location
  if [ "$kind" = publish-job ];then
   case "$path" in
    .github/workflows/release.yml|.github/workflows/release.yaml|.github/workflows/promote.yml|.github/workflows/promote.yaml)
     printf 'entry\t%s\t%s\n' "$path" "$location" >> "$w/publisher-routes";;
   esac
   continue
  fi
  target=$(printf '%s' "$reference" | sh "$SELF/format.sh" decode) || return 2
  case "$kind:$target" in
   job:./.github/workflows/*.yml|job:./.github/workflows/*.yaml)
    if [ ! -f "$w/staged/${target#./}" ];then
     result blocked "$subject" 'the called local workflow has no frozen tracked source' 'track the called workflow or call the shared publisher directly'
     printf 'missing\t%s\t%s\n' "$path" "${location%/uses}" >> "$w/publisher-routes"
    else
     printf 'local\t%s\t%s\t%s\n' "$path" "${location%/uses}" "${target#./}" >> "$w/publisher-routes"
    fi
    continue;;
  esac
  normalized=$(printf '%s' "$target" | tr '[:upper:]' '[:lower:]')
  case "$kind:$normalized" in
   job:*/.github/workflows/publish-release.yml@*|job:*/.github/workflows/publish-release.yaml@*)
    if [ "${normalized%@*}" = mavergreen/shipyard/.github/workflows/publish-release.yml ] &&
       [ "${target%@*}" = "${target%/.github/workflows/*}/.github/workflows/publish-release.yml" ] &&
       printf '%s\n' "${target##*@}" | awk '/^v1([.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*))?$/ {ok=1} END{exit !ok}';then
     printf 'shared\t%s\t%s\n' "$path" "${location%/uses}" >> "$w/publisher-routes"
     result pass "$subject" 'the job calls the canonical shared publisher on its v1 release line' -
    else
     result fail "$subject" 'the publish workflow reference does not select the canonical v1 publisher' 'call Mavergreen/shipyard/.github/workflows/publish-release.yml@v1'
    fi;;
   step:softprops/action-gh-release@*|step:ncipollo/release-action@*|step:actions/create-release@*|step:actions/upload-release-asset@*)
    if [ "$normalized" = softprops/action-gh-release@v3 ] && publisher_authority;then
     printf 'shared\t%s\t%s\n' "$path" "${location%/steps/*}" >> "$w/publisher-routes"
     result pass "$subject" 'the canonical publisher binds its release action to the version, artifact, and caller-token gates' -
    else
     result fail "$subject" 'an authored release action bypasses the validated shared publisher' 'call the shared publish-release workflow'
    fi;;
  esac
 done < "$w/uses"
}
workflow() {
 rm -f "$w/model" || return 2
 sh "$SELF/workflow/model.sh" read "$w/staged/$path" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$w/staged/$path" yaml &&
 if [ "$rule" = shared-publisher-only ];then publisher_uses || return 2;fi
 SHIPYARD_LOCAL_INSTALL=$local_install awk -f "$SELF/structured/json-library.awk" -f "$SELF/workflow/expressions.awk" \
  -v source_kind="$source_kind" -f "$SELF/workflow/script-location-model.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r job step checkout provider command;do
  : > "$w/visited"
  printf '%s' "$command" | sh "$SELF/format.sh" decode > "$w/step" || return 2
  trace "$w/step" "$path:$job/$step" "$checkout" "$provider" 0 "$w/visited" || return 2
 done < "$w/steps"
}
inspect() {
 sh "$SELF/source-scope.sh" "$root" "$w/source" --out "$w/authored" || return 2
 awk -F '\t' -v rule="$rule" '
  $1=="subject" && $7=="tracked" {
   if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
   else if((rule=="shared-publisher-only" || rule=="key-bridge") && $2~/^[.]github\/actions\/.+\/action[.]ya?ml$/)print "composite\t" $2 "\t" $5
   else if($2==".github/actions/install/action.yml")print "installer\t" $2 "\t" $5
   else if($2~/[.](sh|bash)$/)print "shell\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 local_install=0;canonical_root=0
 policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P) || return 2
 if [ "$root" = "$policy_root" ] ||
    { sh "$SELF/git-read.sh" "$root" github-repository > "$w/origin" 2>/dev/null &&
      grep -ixq 'Mavergreen/shipyard' "$w/origin"; };then
  if [ "$root" = "$policy_root" ] ||
     cmp -s "$w/staged/.github/workflows/publish-release.yml" "$policy_root/.github/workflows/publish-release.yml";then
   canonical_root=1
  fi
  if cmp -s "$w/staged/.github/actions/install/action.yml" "$policy_root/.github/actions/install/action.yml" &&
     cmp -s "$w/staged/scripts/policy/shipyard-install-environment.sh" "$SELF/shipyard-install-environment.sh";then
   local_install=1
  fi
 fi
 while IFS="$tab" read -r source_kind encoded digest;do
  case "$source_kind" in workflow|composite);;*)continue;;esac
  path=$(policy_decode_path "$encoded") || return 2
  workflow || return 2
 done < "$w/subjects"
 if [ "$rule" = shared-publisher-only ];then
  awk -F '\t' -f "$SELF/workflow/publisher-routes.awk" "$w/publisher-routes" > "$w/publisher-missing" || return 2
  while IFS="$tab" read -r verdict subject;do
   case "$verdict" in
    fail)result fail "$subject" 'the publish job does not reach the shared publisher' 'call the canonical shared publisher directly or through a tracked reusable workflow';;
    blocked)result blocked "$subject" 'the publish job has an unresolved local publication route' 'provide a tracked non-cyclic route to the shared publisher';;
    *)return 2;;
   esac
  done < "$w/publisher-missing"
 fi
}
source_mode=git
if [ -n "$snapshot" ];then
 source_mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot") || exit 2
fi
snapshot_workflow_source() {
 case "$source_mode" in
  git) sh "$SELF/snapshot.sh" --root "$root" --out "$1";;
  export) sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$1";;
  *) return 2;;
 esac
}
snapshot_workflow_source "$w/source"
if [ -n "$snapshot" ];then cmp -s "$snapshot" "$w/source" || exit 2;fi
if ! inspect;then result blocked . 'the authored workflow source bindings could not be resolved' 'restore complete supported tracked source';fi
if ! snapshot_workflow_source "$w/current" || ! cmp -s "$w/source" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during authored workflow inspection' 'check a fresh complete source snapshot'
fi
if [ ! -s "$w/results" ];then
 case "$rule" in
  script-location)result not-applicable . 'no shared helper location was observed in the workflow shell source' -;;
  shared-publisher-only)result not-applicable . 'no supported release publication was observed in the authored workflow source' -;;
  key-bridge)result not-applicable . 'no hard Sparkle key switch was observed in the authored workflow source' -;;
 esac
fi
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
sort -u "$w/results" > "$w/ordered"
cat "$w/ordered" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/ordered")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
awk -F '\t' '$1=="result" && $3=="blocked" {blocked=1} $1=="result" && $3=="fail" {failed=1} END{exit blocked?2:failed?1:0}' "$w/report"
