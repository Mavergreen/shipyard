#!/bin/sh
# platform: host-agnostic
#   usage: repo-topics.sh family | kinds | retired
#          repo-topics.sh check NAME [TOPIC...]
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

usage() { echo "usage: repo-topics.sh family | kinds | retired | check NAME [TOPIC...]" >&2; exit 2; }
words() { printf '%s\n' $1; }
has() { case " $1 " in *" $2 "*) return 0 ;; esac; return 1; }

[ $# -ge 1 ] || usage
case "$1" in
  family) [ $# -eq 1 ] || usage; words "$FAMILY"; exit 0 ;;
  kinds) [ $# -eq 1 ] || usage; words "$KINDS"; exit 0 ;;
  retired) [ $# -eq 1 ] || usage; words "$RETIRED"; exit 0 ;;
  check) [ $# -ge 2 ] && [ -n "$2" ] || usage ;;
  *) usage ;;
esac
name=$2; shift 2
[ "$name" != .github ] || exit 0

all=" $* "
faults=0
fault() { echo "repo-topics: $name: $*" >&2; faults=$((faults + 1)); }

missing=""
for t in $FAMILY; do has "$all" "$t" || missing="$missing $t"; done
[ -z "$missing" ] || fault "missing family topics:$missing"

kinds=""
for t in $KINDS; do has "$all" "$t" && kinds="$kinds $t"; done
case "$kinds" in
  "") fault "no kind topic; add exactly one of: $KINDS" ;;
  " "*" "*) fault "more than one kind topic:$kinds" ;;
esac

subjects=0
for t in "$@"; do
  if has "$RETIRED" "$t"; then fault "retired topic $t; the family topics cover it"; continue; fi
  case "$t" in
    # platform: bash 3.2 (/bin/sh on 10.9 and on macOS) matches a range in a shell pattern by the locale's
    #           collation: under en_US.UTF-8, a-z holds A to Y and A-Z holds b to z, so one case is spelled out (QUEUE 408)
    [abcdefghijklmnopqrstuvwxyz0123456789]*) ;;
    *) fault "topic '$t' must start with a lowercase letter or digit"; continue ;;
  esac
  case "$t" in
    *[!abcdefghijklmnopqrstuvwxyz0-9-]*) fault "topic '$t' may hold only a-z, 0-9 and -"; continue ;;
  esac
  [ "${#t}" -le 50 ] || { fault "topic '$t' is longer than 50 characters"; continue; }
  has "$FAMILY $KINDS" "$t" || subjects=$((subjects + 1))
done
[ $# -le 20 ] || fault "$# topics; GitHub allows at most 20"

[ "$faults" -eq 0 ] || exit 1
[ "$subjects" -gt 0 ] || echo "repo-topics: $name: warning: no subject topic says what the software is" >&2
exit 0
