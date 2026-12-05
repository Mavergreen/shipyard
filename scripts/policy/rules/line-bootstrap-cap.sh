#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-line-bootstrap-cap-test.sh -- a tracked lined Go release caps its root pin and setup-go bootstrap compiler together.
# spec: tests/policy-line-discovery-test.sh -- preserve the removal of notification-only Go line watchers.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1:-}
case "$id" in line-bootstrap-cap|line-discovery-by-consumer);;*)exit 2;;esac
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/go-bootstrap-cap.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/../lib/vercmp.sh"
tab=$(printf '\t')
: > "$w/results"
conf=.github/renovate.json
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
tracked() { awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"; }
freeze() { sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$1" "$2"; }
inspect_config() {
 freeze "$conf" "$w/config" &&
 sh "$SELF/structured/read.sh" read-json "$w/config" --out "$w/json" &&
 sh "$SELF/structured/bind-source.sh" "$w/json" "$w/config" json
}
line_discovery() {
 if tracked NEXT-LINE-WATCH;then
  result fail NEXT-LINE-WATCH 'the retired tracked next-line watch file would restore the separate notification route' 'remove the watcher and review a consumer build that needs the next line'
  return
 fi
 origin=$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null) || origin=
 go_origin=0
 if printf '%s\n' "$origin" | grep -Eiq '^mavergreen/golang-[0-9]+$';then go_origin=1;fi
 if tracked "$conf";then
  inspect_config && awk -v inspect=notification -v go_repository="$go_origin" -f "$SELF/go-bootstrap-renovate.awk" "$w/json" > "$w/watches" || return 2
  if [ -s "$w/watches" ];then
   result fail "$conf" 'the retired notification-only Go release manager is still declared' 'use a consumer build failure to review the need for a new line'
   return
  fi
  manager=$(awk -v inspect=identify -v go_repository="$go_origin" -f "$SELF/go-bootstrap-renovate.awk" "$w/json") || return 2
 elif [ "$go_origin" = 1 ];then return 2
 else manager=;fi
 if [ -n "$manager" ] || [ "$go_origin" = 1 ];then
  result pass "$conf" 'the authored Go line leaves next-line discovery to a consumer build' -
 else result not-applicable . 'no declared Go release line was observed' -;fi
}
inspect() {
 origin=$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null) || origin=
 repo_line=$(printf '%s\n' "$origin" | awk 'tolower($0)~/^mavergreen\/golang-[0-9]+$/ {sub(/.*-/,"");print}')
 manager=
 if tracked "$conf";then
  inspect_config || return 2
  manager=$(awk -v inspect=identify -v go_repository="$repo_line" -f "$SELF/go-bootstrap-renovate.awk" "$w/json") || return 2
 fi
 if [ -z "$manager$repo_line" ];then
  result not-applicable . 'no declared Go bootstrap line was observed' -;return
 fi
 if ! tracked UPSTREAM_VERSION;then
  result fail UPSTREAM_VERSION 'the Go bootstrap line has no tracked root pin' 'commit the root Go version for this line';return
 fi
 freeze UPSTREAM_VERSION "$w/upstream" || return 2
 if ! awk -v check_basis=minor -f "$SELF/scaffold-line.awk" "$w/upstream" > "$w/line";then
  result fail UPSTREAM_VERSION 'the Go bootstrap line does not have a supported root Go version' 'record one bare Go version';return
 fi
 IFS="$tab" read -r line cap < "$w/line" || return 2
 if { [ -n "$repo_line" ] && [ "$repo_line" != "$line" ]; } || [ "$manager" != "go-$line" ];then
  result fail "$conf" "the root Go pin requires the tracked go-$line Renovate dependency" 'keep the root pin and its declared dependency on the same line';return
 fi
 awk -v inspect=caps -v dependency="$manager" -v bound="$cap" -f "$SELF/go-bootstrap-renovate.awk" "$w/json" > "$w/caps" || return 2
 IFS="$tab" read -r upstream bootstrap < "$w/caps" || return 2
 if [ "$upstream" != pass ];then
  result "$upstream" "$conf" "the upstream dependency $manager must have one applicable bound $cap" 'cap the tracked root Go dependency at the next line';return
 fi
 if [ "$bootstrap" != pass ];then
  result "$bootstrap" "$conf" "the bootstrap dependency go must have one applicable bound $cap" 'give the setup-go dependency the same next-line bound';return
 fi
 release=
 for path in .github/workflows/release.yml .github/workflows/release.yaml;do
  if tracked "$path";then [ -z "$release" ] || return 2;release=$path;fi
 done
 if [ -z "$release" ];then
  result blocked . 'the Go bootstrap cap has no tracked release workflow to bind' 'restore the release workflow that supplies the compiler input';return
 fi
 freeze "$release" "$w/release" &&
 sh "$SELF/workflow/model.sh" read "$w/release" --out "$w/yaml" &&
 sh "$SELF/structured/bind-source.sh" "$w/yaml" "$w/release" yaml &&
 awk -f "$SELF/workflow/go-bootstrap.awk" "$w/yaml" > "$w/setup-unsorted" &&
 sort "$w/setup-unsorted" > "$w/setup" || return 2
 if [ ! -s "$w/setup" ];then
  result blocked "$release" 'no direct setup-go bootstrap could be bound to the declared cap' 'bind the Go release bootstrap to a tracked supported compiler input';return
 fi
 while IFS="$tab" read -r step go_version;do
  if ! printf '%s\n' "$go_version" | awk '/^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)([.]([0-9]+|x))?$/ {found=1} END{exit !found}';then
   result blocked "$release:$step" 'the setup-go bootstrap compiler is not a bounded Go version' 'use a literal Go minor or exact patch below the Renovate line cap'
  else
   version=${go_version%.x}
   comparison=$(ver_cmp "$version" "${cap#<}") || return 2
   if [ "$comparison" != -1 ];then
    result fail "$release:$step" "the setup-go bootstrap compiler $go_version crosses $cap" 'select a bootstrap compiler below the next Go line'
   fi
  fi
 done < "$w/setup"
 if [ ! -s "$w/results" ];then
  result pass "$conf" "the root Go dependency and actual setup-go bootstrap share the same next-line bound $cap" -
 fi
}
if [ "$kind" = non-product ];then
 result not-applicable . 'no declared Go bootstrap line was observed' -
elif [ "$id" = line-discovery-by-consumer ];then
 if ! line_discovery;then
  result blocked "$conf" 'the authored Go release-line tracker could not be verified' 'restore a regular tracked Renovate configuration'
 fi
elif ! inspect;then
 : > "$w/results"
 result blocked . 'the tracked Go bootstrap inputs or Renovate config could not be verified' 'restore the complete regular source and explicit bounds'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
