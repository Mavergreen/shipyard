#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-queue-local-test.sh -- read the tracked plugin, its PreToolUse route and the local queue guidance carried by its permission decision.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = queue-local ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-queue-local.XXXXXX");trap 'rm -rf "$w"' EXIT
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'schema\tshipyard-policy/v1\nresult\tqueue-local\t%s\t%s\t%s\t%s\nend\t1\n' \
  "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")"
}
tracked() {
 awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
}
freeze_required() {
 if ! tracked "$1";then
  result fail "$1" "$3 is no longer tracked" 'restore the published queue permission hook and its regression coverage'
  exit 0
 fi
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$1" "$2";then
  result blocked "$1" "$3 could not be frozen as a regular file" 'restore unchanged regular source'
  exit 0
 fi
}
bind_json() {
 sh "$SELF/structured/read.sh" read-json "$1" --out "$2" && sh "$SELF/structured/bind-source.sh" "$2" "$1" json
}
policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P)
if [ "$root" != "$policy_root" ] &&
   ! { sh "$SELF/git-read.sh" "$root" github-repository > "$w/repository" 2>/dev/null && grep -ixq 'Mavergreen/shipyard' "$w/repository"; };then
 result not-applicable . 'this contract applies to the Shipyard plugin provider checkout' -
 exit 0
fi
plugin=claude-plugins/mavergreen
marketplace=.claude-plugin/marketplace.json
definition=$plugin/.claude-plugin/plugin.json
hooks=$plugin/hooks/hooks.json
handler=$plugin/hooks/work-items-go-in-the-queue.sh
suite=tests/work-items-hook-test.sh
freeze_required "$marketplace" "$w/marketplace.json" 'the published plugin marketplace source'
freeze_required "$definition" "$w/plugin.json" 'the plugin definition'
freeze_required "$hooks" "$w/hooks.json" 'the published permission hook configuration'
freeze_required "$handler" "$w/handler" 'the published permission hook'
freeze_required "$suite" "$w/suite" 'the hook regression suite'
for model in marketplace plugin hooks;do
 if ! bind_json "$w/$model.json" "$w/$model";then
  result blocked "$hooks" 'the published plugin manifests cannot be read as unchanged structured source' 'restore the regular JSON plugin configuration'
  exit 0
 fi
done
if ! awk -F '\t' -v expected="./$plugin" '
 $1=="scalar" && $3=="string" {value[$2]=$4}
 END {
  for(path in value)if(path~/^[$]\/plugins\/[0-9]+\/name$/ && value[path]=="mavergreen") {
   root=path;sub(/\/name$/,"",root);seen++;if(value[root "/source"]==expected)matched++
  }
  exit seen!=1 || matched!=1
 }' "$w/marketplace" ||
   ! awk -F '\t' '$1=="scalar" && $2=="$/name" && $3=="string" && $4=="mavergreen" {found++} END{exit found!=1}' "$w/plugin";then
 result fail "$marketplace" 'the marketplace does not select the tracked Mavergreen plugin' 'publish the tracked Mavergreen plugin from its declared source path'
 exit 0
fi
if ! awk -F '\t' '
 $1~/^(map|list|scalar)$/ {shape[$2]=$1;type[$2]=$3;value[$2]=$4}
 function false_or_absent(path) {return !(path in shape) || (type[path]=="boolean" && value[path]=="false")}
 END {
  for(path in value)if(path~/^[$]\/hooks\/PreToolUse\/[0-9]+\/matcher$/ && type[path]=="string" &&
                        value[path]=="^(Bash|mcp__.*(create_issue|create_pull_request).*)$") {
   root=path;sub(/\/matcher$/,"",root)
   if(root "/if" in shape)continue
   for(command in value)if(index(command,root "/hooks/")==1 && command~/\/command$/ && value[command]=="sh \"${CLAUDE_PLUGIN_ROOT}/hooks/work-items-go-in-the-queue.sh\"") {
    hook=command;sub(/\/command$/,"",hook)
    if(value[hook "/type"]=="command" && !(hook "/if" in shape) && false_or_absent(hook "/once") &&
       false_or_absent(hook "/async") && false_or_absent(hook "/asyncRewake"))matched++
   }
  }
  exit matched!=1
 }' "$w/hooks";then
 result fail "$hooks" 'the plugin needs one PreToolUse matcher for the local queue permission hook' 'register the shipped issue and pull request permission hook'
 exit 0
fi
if ! awk '
 $0=="cat <<" sprintf("%cJSON%c",39,39) {open++;emit=1;next}
 $0=="JSON" && emit {closed++;emit=0;next}
 emit {print}
 END{exit open!=1 || closed!=1}
' "$w/handler" > "$w/decision.json" || ! bind_json "$w/decision.json" "$w/decision" ||
   ! awk -F '\t' '
    $1=="scalar" && $3=="string" {value[$2]=$4}
    END {
     root="$/hookSpecificOutput/";reason=value[root "permissionDecisionReason"]
     exit value[root "hookEventName"]!="PreToolUse" || value[root "permissionDecision"]!="ask" ||
          !index(reason,".superpowers/") || !index(reason,"QUEUE.md") || !index(reason,"express permission") ||
          !index(reason,"Approve only if you asked for it.")
    }
   ' "$w/decision";then
 result fail "$handler" 'the hook must request express permission and give the ignored local queue location' 'restore its ask decision and local queue guidance'
 exit 0
fi
if ! host=$(sh "$SELF/../host-of.sh" "$w/suite") || [ "$host" != host-agnostic ];then
 result fail "$suite" 'the hook regression suite must run on the strict Linux test runner' 'keep the regression suite host-agnostic'
 exit 0
fi
result pass "$hooks" 'the published PreToolUse permission hook retains its local queue guidance and strict regression suite' -
