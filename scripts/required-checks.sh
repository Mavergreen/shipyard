#!/bin/sh
# platform: host-agnostic
# usage: required-checks.sh [DIR]
# spec: tests/required-checks.bats -- export sorted declared check contexts through the complete native workflow model, never a second YAML parser.
set -eu
LC_ALL=C;export LC_ALL
[ $# -le 1 ] || { echo 'usage: required-checks.sh [DIR]' >&2;exit 2; }
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
dir=${1:-.}
w=$(mktemp -d "${TMPDIR:-/tmp}/required-checks.XXXXXX");trap 'rm -rf "$w"' EXIT
 git -c core.quotePath=false -C "$dir" ls-files -- .github/workflows > "$w/files" || { echo "required-checks: cannot list $dir workflows" >&2;exit 2; }
dir=$(CDPATH='' cd "$dir" && pwd -P) || exit 2
: > "$w/checks";status=0
while IFS= read -r path;do
 case "$path" in \"*)echo 'required-checks: unsupported quoted Git path' >&2;exit 2;;esac
 case "$path" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)continue;;esac
 stem=${path##*/};stem=${stem%.*}
 if [ -L "$dir/$path" ] || ! sh "$SELF/policy/workflow/model.sh" read "$dir/$path" --out "$w/model";then
  echo "required-checks: $path: cannot parse tracked workflow" >&2;status=1;continue
 fi
 SHIPYARD_CHECKS_SOURCE=$path SHIPYARD_CHECKS_STEM=$stem \
  awk -v source="$path" -v stem="$stem" -f "$SELF/policy/workflow/required-checks.awk" "$w/model" >> "$w/checks" || status=1
 rm "$w/model"
done < "$w/files"
[ "$status" = 0 ] || exit 1
LC_ALL=C sort -u "$w/checks"
