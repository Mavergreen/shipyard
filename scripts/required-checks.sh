#!/bin/sh
# platform: host-agnostic
# usage: required-checks.sh [--snapshot FILE] [DIR]
# spec: tests/required-checks.bats -- discover only required check contexts with source-bound gate wiring through the native workflow model.
set -eu
LC_ALL=C;export LC_ALL
snapshot=
if [ "${1:-}" = --snapshot ];then
 [ "$#" -ge 2 ] || exit 2
 snapshot=$2
 shift 2
fi
[ "$#" -le 1 ] || { echo 'usage: required-checks.sh [--snapshot FILE] [DIR]' >&2;exit 2; }
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
dir=${1:-.}
w=$(mktemp -d "${TMPDIR:-/tmp}/required-checks.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/policy/git-read.sh" "$dir" ls-files -- .github/workflows > "$w/files" || { echo "required-checks: cannot list $dir workflows" >&2;exit 2; }
dir=$(CDPATH='' cd "$dir" && pwd -P) || exit 2
awk '
 /^"/ {bad=1;next}
 /^[.]github\/workflows\/[^\/]+[.]ya?ml$/ {print}
 END{exit bad?2:0}
' "$w/files" > "$w/workflows" || { echo 'required-checks: unsupported quoted Git path' >&2;exit 2; }
if [ -z "$snapshot" ] && [ ! -s "$w/workflows" ];then exit 0;fi
sh "$SELF/policy/snapshot.sh" --root "$dir" --out "$w/source" || exit 2
if [ -n "$snapshot" ] && ! cmp -s "$snapshot" "$w/source";then
 echo 'required-checks: checkout does not match the supplied source snapshot' >&2
 exit 2
fi
: > "$w/checks";status=0
while IFS= read -r path;do
 stem=${path##*/};stem=${stem%.*}
 if ! sh "$SELF/policy/freeze-input.sh" "$dir" "$w/source" "$path" "$w/workflow" ||
    ! sh "$SELF/policy/workflow/model.sh" read "$w/workflow" --out "$w/model" ||
    ! sh "$SELF/policy/structured/bind-source.sh" "$w/model" "$w/workflow" yaml;then
  echo "required-checks: $path: cannot parse tracked workflow" >&2
  status=1
 elif ! SHIPYARD_CHECKS_SOURCE=$path SHIPYARD_CHECKS_STEM=$stem \
  awk -v source="$path" -v stem="$stem" -f "$SELF/policy/workflow/required-checks.awk" "$w/model" >> "$w/checks";then
  status=1
 fi
 rm -f "$w/workflow" "$w/model"
done < "$w/workflows"
[ "$status" = 0 ] || exit 1
if grep -qxF '@local-required-gate' "$w/checks";then
 if ! sh "$SELF/policy/workflow/producer.sh" --root "$dir" --snapshot "$w/source" --contract required-gate/v1 --out "$w/producer";then
  echo 'required-checks: the local required-gate producer does not match the registered source' >&2
  exit 2
 fi
fi
sh "$SELF/policy/snapshot.sh" --root "$dir" --out "$w/after" || exit 2
if ! cmp -s "$w/source" "$w/after";then
 echo 'required-checks: workflow source changed during discovery' >&2
 exit 2
fi
awk '$0!="@local-required-gate"' "$w/checks" > "$w/contexts"
LC_ALL=C sort -u "$w/contexts"
