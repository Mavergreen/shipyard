#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-macos-job-facts-test.sh -- resolve literal and matrix Mac runner labels and smoke dependencies using shared readers.
set -eu
LC_ALL=C; export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
platforms=0
if [ "${1-}" = --platforms ];then platforms=1;shift;fi
[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-macos-jobs.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/model.sh" read "$1" --out "$w/model"
sh "$SELF/../structured/bind-source.sh" "$w/model" "$1" yaml
awk -v platforms="$platforms" -f "$SELF/macos-jobs.awk" "$w/model" > "$w/selected"
: > "$w/facts"
tab=$(printf '\t')
while IFS="$tab" read -r kind job path placement; do
  case "$kind" in
    matrix)
      model=$w/matrix-$job
      if [ ! -f "$model" ] && ! sh "$SELF/matrix.sh" --model "$w/model" --job "$job" --out "$model"; then
        printf 'unknown\t%s\n' "$job" >> "$w/facts"
        continue
      fi
      awk -F '\t' -v path="$path" -v job="$job" -v placement="$placement" '
        $1=="tuple" {tuples++}
        $1=="scalar" && $3==path && $4=="string" {
          measured++
          if (tolower($5)~/^(macos|xcode)-/) mac=1
          if (tolower($5)~/^ubuntu-[a-z0-9.-]+$/) ubuntu++
        }
        END {
          if (mac) print "mac\t" job
          if (tuples && ubuntu==tuples && placement=="single")print "linux\t" job
          if (measured!=tuples) print "unknown\t" job
        }
      ' "$model" >> "$w/facts";;
    *) printf '%s\t%s\n' "$kind" "$job" >> "$w/facts";;
  esac
done < "$w/selected"
sort -u "$w/facts"
