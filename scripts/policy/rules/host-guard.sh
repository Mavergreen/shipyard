#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-host-guard-test.sh -- freeze authored shell source before applying the existing line-scoped guarded-call policy.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = host-guard-explicit ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-host-guard.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\thost-guard-explicit\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
shell_shebang() {
 [ "$(head -c 2 "$1")" = '#!' ] &&
 awk 'NR==1 {exit !($0~/^#![ \t]*\/[^ \t]*\/(sh|bash|dash|ksh|zsh)([ \t]|$)/ ||
                    $0~/^#![ \t]*\/[^ \t]*\/env[ \t]+(sh|bash|dash|ksh|zsh)([ \t]|$)/)}' "$1"
}
verify() {
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '
  $1=="subject" && $7=="tracked" && $2!~/^scripts\/templates\// {
   if($2~/[.](sh|bash|bats)$/)print "shell\t" $2 "\t" $5
   else if($3=="file" && $4~/[1357]$/)print "executable\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 eligible=0
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  file=$w/staged/$path
  if [ "$source_kind" = executable ] && ! shell_shebang "$file";then continue;fi
  template=$SELF/../templates/${path##*/}
  if [ -f "$template" ] && cmp -s "$file" "$template";then continue;fi
  rc=0;host=$(sh "$SELF/../host-of.sh" "$file") || rc=$?
  case "$rc" in
   0)[ "$host" = host-agnostic ] || continue;;
   1)continue;;
   *)result blocked "$path" 'the shell has no unambiguous host declaration' 'declare its host once in its header';continue;;
  esac
  eligible=$((eligible+1))
  if ! awk -f "$SELF/../host-tools.awk" "$file" > "$w/hits";then
   result blocked "$path" 'the host tool lexer could not inspect the shell source' 'restore supported complete shell source';continue
  fi
  while IFS="$tab" read -r line tool command;do
   result fail "$path:$line" "host-agnostic shell calls $tool without an adjacent named guard" \
    'put the guarded macOS-only call marker with its guard directly above the call'
  done < "$w/hits"
 done < "$w/subjects"
 if [ ! -s "$w/results" ];then
  if [ "$eligible" = 0 ];then result not-applicable . 'no tracked authored shell has a host-agnostic declaration' -
  else result pass . "the $eligible host-agnostic shell files carry explicit guards on macOS-only calls" -;fi
 fi
}
if ! verify;then
 result blocked . 'the tracked shell inventory could not be bound to complete source' 'restore unchanged regular authored shell source'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
