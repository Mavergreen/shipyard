#!/bin/sh
# platform: host-agnostic
#   usage: repo-topics.sh family | kinds | retired | scope NAME
#          repo-topics.sh check NAME [TOPIC...]
#          repo-topics.sh missing-family NAME [TOPIC...] prints only the mandatory additions
#          when the complete set can be preserved and the result meets the topic rules.
#          family, kinds and retired print the family's topic vocabulary, one per line. check exits 0
#          when TOPIC... meets the rule for the repo NAME: every family topic, exactly one kind topic,
#          no retired spelling, each in GitHub's form (a-z, 0-9 and -, starting with a letter or digit,
#          at most 50 characters), at most 20 in all. Otherwise it names each fault on stderr and exits 1.
#          A repo with no subject topic (one beyond the family and kind topics) passes with a warning.
#          The org profile repo, .github, always passes. Exits 2 on a usage error.
# spec: SKILL.md "Creating a family repo"
set -eu
FAMILY="mavergreen mavericks macos osx retrocomputing"
KINDS="toolchain library cli desktop-app system-extension build-infrastructure"
RETIRED="macosx mac-os-x osx-mavericks macos-mavericks macosx-mavericks osx-10-9 macos-10-9"

usage() { echo "usage: repo-topics.sh family | kinds | retired | scope NAME | check NAME [TOPIC...] | missing-family NAME [TOPIC...] | check-rule subjects NAME [TOPIC...]" >&2; exit 2; }
words() { printf '%s\n' $1; }
scope() { case "$1" in .github) printf 'exempt\n' ;; *) printf 'required\n' ;; esac; }
contains() {
  wanted=$1; shift
  for candidate in "$@";do [ "$candidate" != "$wanted" ] || return 0;done
  return 1
}
has() { case " $1 " in *" $2 "*) return 0 ;; esac; return 1; }

[ $# -ge 1 ] || usage
show_subjects=no;repair_family=no
case "$1" in
  family) [ $# -eq 1 ] || usage; words "$FAMILY"; exit 0 ;;
  kinds) [ $# -eq 1 ] || usage; words "$KINDS"; exit 0 ;;
  retired) [ $# -eq 1 ] || usage; words "$RETIRED"; exit 0 ;;
  scope)
    [ $# = 2 ] && [ -n "$2" ] || usage
    scope "$2"
    exit 0 ;;
  missing-family) [ $# -ge 2 ] && [ -n "$2" ] || usage;selected=all;repair_family=yes ;;
  check) [ $# -ge 2 ] && [ -n "$2" ] || usage; selected=all ;;
  check-rule)
    [ $# -ge 3 ] || usage
    selected=$2
    case "$selected" in family|kind|validity) ;; subjects) selected=all;show_subjects=yes ;; *) usage ;; esac
    shift
    [ -n "$2" ] || usage ;;
  *) usage ;;
esac
name=$2; shift 2
[ "$(scope "$name")" = required ] || exit 0
faults=0
fault() {
  category=$1; shift
  [ "$selected" = all ] || [ "$selected" = "$category" ] || return 0
  echo "repo-topics: $name: $*" >&2
  faults=$((faults + 1))
}

missing=""
for t in $FAMILY; do contains "$t" "$@" || missing="$missing $t"; done
[ "$repair_family" = yes ] || [ -z "$missing" ] || fault family "missing family topics:$missing"

kinds=""
for t in $KINDS; do contains "$t" "$@" && kinds="$kinds $t"; done
case "$kinds" in
  "") fault kind "no kind topic; add exactly one of: $KINDS" ;;
  " "*" "*) fault kind "more than one kind topic:$kinds" ;;
esac

subjects=0;seen=
for t in "$@"; do
  if has "$RETIRED" "$t"; then fault validity "retired topic $t; the family topics cover it"; continue; fi
  case "$t" in
    [a-z0-9]*) ;;
    *) fault validity "topic '$t' must start with a lowercase letter or digit"; continue ;;
  esac
  case "$t" in
    *[!a-z0-9-]*) fault validity "topic '$t' may hold only a-z, 0-9 and -"; continue ;;
  esac
  [ "${#t}" -le 50 ] || { fault validity "topic '$t' is longer than 50 characters"; continue; }
  if [ "$repair_family" = yes ];then
    if has "$seen" "$t";then fault validity "duplicate observed topic $t";fi
    seen="$seen $t"
  fi
  has "$FAMILY $KINDS" "$t" || subjects=$((subjects + 1))
done
[ $# -le 20 ] || fault validity "$# topics; GitHub allows at most 20"

if [ "$repair_family" = yes ];then
  total=$#
  for t in $missing;do total=$((total + 1));done
  [ "$total" -le 20 ] || fault validity "$total topics after adding the family topics; GitHub allows at most 20"
  [ "$faults" -eq 0 ] || exit 1
  [ -z "$missing" ] || words "$missing"
  exit 0
fi
[ "$faults" -eq 0 ] || exit 1
[ "$selected" != all ] || [ "$subjects" -gt 0 ] || echo "repo-topics: $name: warning: no subject topic says what the software is" >&2
[ "$show_subjects" != yes ] || printf '%s\n' "$subjects"
exit 0
