#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-shell-contracts-test.sh -- measure the source-bound authored shell set, including modeled guest steps.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-};shift
case "$id" in
 subshell-status-read)inspection=--inspect-subshells;;
 assertions-fail)inspection=--inspect-assertions;;
 no-python-native)inspection=;;
 *)exit 2;;
esac
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind);;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-shell.XXXXXX")
trap 'rm -rf "$w"' EXIT
tab=$(printf '\t')
: > "$w/results"
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$@" >> "$w/results"; }
publish() {
 printf 'schema\tshipyard-policy/v1\n'
 cat "$w/results"
 printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
 exit 0
}
if ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored shell scope could not be bound' 'restore verified tracked inputs and vendored pins'
 publish
fi
# spec: tests/policy-shell-contracts-test.sh -- freeze the complete shell source set before analysis and hash all captured regular files in batches.
awk -F '\t' -v rule="$id" '$1=="subject" && $7=="tracked" {
 if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ ||
    (rule!="no-python-native" && ($2~/[.]bats$/ ||
      ($2~/[.](sh|bash)$/ && (rule=="subshell-status-read" || $2~/(^|\/)tests\//)))))
  print $2 "\t" $3 "\t" $5
}' "$w/authored" > "$w/paths"
mkdir "$w/frozen"; : > "$w/frozen-members"; : > "$w/frozen-slots"
slot=0
while IFS="$tab" read -r encoded kind digest;do
 slot=$((slot+1))
 path=$encoded
 case "$encoded" in *%*)path=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode) || exit 2;;esac
 case "$path" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*)exit 2;;esac
 if [ "$kind" != file ] || [ ! -f "$root/$path" ] || [ -L "$root/$path" ] ||
    ! cp "$root/$path" "$w/frozen/$slot";then
  result blocked "$encoded" 'shell source cannot be frozen from the tracked snapshot' 'restore the regular source file'
  continue
 fi
 printf '%s\t%s\t%s\n' "$slot" "$digest" "$encoded" >> "$w/frozen-members"
 printf '%s\n' "$slot" >> "$w/frozen-slots"
done < "$w/paths"
if [ -s "$w/frozen-slots" ];then
 if ! (cd "$w/frozen" && xargs shasum -a 256 < "$w/frozen-slots") > "$w/frozen-hashes" ||
    ! LC_ALL=C awk '
     FILENAME==ARGV[1] {expected[$2]=$1;next}
     {split($0,record,"\t");if(!(record[1] in expected) || seen[record[1]]++ || expected[record[1]]!=record[2])bad=1}
     END {for(file in expected)if(seen[file]!=1)bad=1;exit bad ? 2 : 0}
    ' "$w/frozen-hashes" "$w/frozen-members" ||
    ! (cd "$w/frozen" && xargs cat < "$w/frozen-slots") > "$w/frozen-bytes" ||
    ! LC_ALL=C tr -d '\000' < "$w/frozen-bytes" > "$w/nonul" ||
    ! cmp -s "$w/frozen-bytes" "$w/nonul";then
  result blocked . 'captured shell sources are malformed or differ from the snapshot' 'restore stable regular source files'
  publish
 fi
fi
: > "$w/units";: > "$w/members"
units=$(LC_ALL=C awk -F '\t' -v frozen="$w/frozen" -v units="$w/units" -v members="$w/members" '
 $3~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ {next}
 {
  file=frozen "/" $1
  print ++count "\t" $3 >> members
  print "@@unit\t" count >> units
  row=0
  while((rc=(getline text < file))>0)print ++row "\t" text >> units
  close(file)
  if(rc<0)bad=1
 }
 END {if(bad)exit 2;print count+0}
' "$w/frozen-members") || exit 2
awk -F '\t' '$3~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/' "$w/frozen-members" > "$w/workflows"
add_unit() {
 units=$((units+1))
 printf '%s\t%s\n' "$units" "$encoded" >> "$w/members"
 printf '@@unit\t%s\n' "$units" >> "$w/units"
 LC_ALL=C awk -v start="$1" '{print start+NR-1 "\t" $0}' "$2" >> "$w/units"
}
# spec: tests/policy-native-guest-python-test.sh -- trace only literal local shell invocations tied to frozen tracked inputs.
trace_python() {
  trace_file=$1; trace_subject=$2; trace_start=$3; trace_mode=$4
  if ! LC_ALL=C awk -v check=native-python -f "$SELF/../host-tools.awk" "$trace_file" > "$w/python-calls";then
   result blocked "$trace_subject" 'guest shell commands could not be inspected' 'restore the native shell command reader'
   return
  fi
  if [ "$trace_mode" = @exec ] && LC_ALL=C awk '
    FNR==1 && /^#!.*[\/[:space:]]python3([.][0-9]+)?([[:space:]]|$)/ {found=1}
    END {exit !found}
   ' "$trace_file";then
   result fail "$trace_subject" 'guest script shebang invokes Python 3' 'use a portable interpreter or move the operation to the hosted runner'
  fi
  trace_cwd=yes
  if ! LC_ALL=C awk -F '\t' '$2=="@cwd" {changed=1} END{exit changed}' "$w/python-calls";then trace_cwd=no;fi
  while IFS="$tab" read -r line command path;do
   case "$command" in
    @cwd) ;;
    @exec|@shell)
     if [ "$trace_cwd" = no ];then
      result blocked "$trace_subject" "shell working directory cannot be bound for $path" 'keep the guest operation in its checkout or provide native execution evidence'
     else
      printf '%s\t%s\n' "$command" "$path" >> "$w/python-next"
     fi;;
    *) result fail "$trace_subject" "guest shell uses $command near line $((trace_start+line-1))" 'use a portable interpreter or move that step to the hosted runner';;
   esac
  done < "$w/python-calls"
}
if [ "$id" = no-python-native ];then
 : > "$w/python-next"
 : > "$w/python-seen"
fi
while IFS="$tab" read -r slot digest encoded;do
 source=$w/frozen/$slot
 rm -f "$w/model"
 if ! sh "$SELF/workflow/model.sh" read "$source" --out "$w/model" ||
    ! sh "$SELF/structured/bind-source.sh" "$w/model" "$source" yaml ||
    ! LC_ALL=C awk -f "$SELF/workflow/guest-shell.awk" "$w/model" > "$w/guest";then
  result blocked "$encoded" 'guest shell steps could not be enumerated' 'use supported literal workflow step inputs'
  continue
 fi
 while IFS="$tab" read -r first body;do
  if ! printf '%s\n' "$body" | sh "$SELF/format.sh" decode > "$w/guest-script";then
   result blocked "$encoded" 'guest shell step could not be decoded' 'restore a supported workflow scalar'
   continue
  fi
  if [ "$id" = no-python-native ];then
   units=$((units+1))
   trace_python "$w/guest-script" "$encoded" "$first" guest
  else
   add_unit "$first" "$w/guest-script"
  fi
 done < "$w/guest"
done < "$w/workflows"
if [ "$units" = 0 ];then
 [ -s "$w/results" ] || result not-applicable . 'no tracked shell scripts or guest step inputs apply' '-'
 publish
fi
if [ "$id" = no-python-native ];then
 root_physical=$(CDPATH='' cd "$root" && pwd -P)
 while [ -s "$w/python-next" ];do
  LC_ALL=C sort -u "$w/python-next" > "$w/python-batch"
  : > "$w/python-next"
  while IFS="$tab" read -r mode target;do
   key="$mode$tab$target"
   if grep -qxF "$key" "$w/python-seen";then continue;fi
   printf '%s\n' "$key" >> "$w/python-seen"
   parent=${target%/*}; [ "$parent" != "$target" ] || parent=.
   physical=$(CDPATH='' cd "$root/$parent" 2>/dev/null && pwd -P) || physical=
   case "$physical/" in
    "$root_physical/"*)
     rm -f "$w/python-source"
     if sh "$SELF/freeze-input.sh" "$root" "$w/authored" "$target" "$w/python-source";then
      units=$((units+1))
      trace_python "$w/python-source" "$target" 1 "$mode"
      continue
     fi;;
   esac
   result blocked "$target" 'guest shell dependency is not a verified authored script' 'restore the tracked regular source or provide native execution evidence'
  done < "$w/python-batch"
 done
 [ -s "$w/results" ] || result pass . "no Python 3 command in $units guest inputs and literal authored dependencies" '-'
 publish
fi
# spec: tests/unchecked-subshell-test.sh -- legacy exceptions bind to the exact registered GitHub repository and source path.
repo=$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null) || repo=
: > "$w/grandfathered"
if [ "$id" = subshell-status-read ] && [ -n "$repo" ] && [ -f "$SELF/../conventions-grandfathered" ];then
 awk -v repo="${repo#*/}" '$1=="unchecked-subshell" && $2==repo {sub(/^[^ ]+ [^ ]+ /,"");print}' "$SELF/../conventions-grandfathered" > "$w/grandfathered"
fi
if sh "$SELF/../check-shell-portability.sh" "$inspection" "$w/units" > "$w/findings" &&
   LC_ALL=C awk -F '\t' -v id="$id" '
   BEGIN {OFS="\t"}
   FILENAME==ARGV[1] {grandfathered[$0]=1;next}
   FILENAME==ARGV[2] {path[$1]=$2;next}
   function result(rule,status,subject,message,remedy) {print "result",rule,status,subject,message,remedy}
   {
    if(!($1 in path) || completed[$1]) {bad=1;next}
    if(NF==2 && $2=="complete") {completed[$1]=1;next}
    if(NF==4 && $2=="parse") {
     completed[$1]=1
     result(id,"blocked",path[$1],"unsupported shell syntax near line " $3,"use source syntax supported by the shared shell analyzer")
     next
    }
    if(NF!=3 || $2!~/^[1-9][0-9]*$/ ||
       ($3!="exempt" && ((id=="subshell-status-read" && $3!~/^(subshell|arith)$/) ||
                          (id=="assertions-fail" && $3!~/^(assert|neg)$/)))) {bad=1;next}
    if($3=="exempt" || path[$1] in grandfathered) {
     remedy=($3=="exempt" ? "see the inline portability-ok reason" : "remove the path exception when the status is checked")
     result(id,"exempt-with-record",path[$1],"documented status exception at line " $2,remedy)
    } else if(id=="assertions-fail") {
     construct=($3=="assert" ? "[[ ... ]]" : "! command")
     result(id,"fail",path[$1],"unhandled " construct " assertion at line " $2,"use an explicit failure guard or Bats run !")
    } else result(id,"fail",path[$1],"unread " $3 " status at line " $2,"check the status without disabling errexit inside a multi-command subshell")
   }
   END {for(unit in path)if(!completed[unit])bad=1;exit bad ? 2 : 0}
   ' "$w/grandfathered" "$w/members" "$w/findings" > "$w/typed-findings";then
 cat "$w/typed-findings" >> "$w/results"
 if [ ! -s "$w/results" ];then
  case "$id" in
   assertions-fail)result pass . "checked assertion status handling in $units subjects" '-';;
   *)result pass . "checked shell status handling in $units subjects" '-';;
  esac
 fi
else
 result blocked . 'shell analysis did not complete for the frozen subject set' 'repair the shared shell analyzer'
fi
publish
