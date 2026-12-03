#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-model-binding-test.sh -- complete fresh parser models bind exactly the requested regular source path, bytes and format; source paths are data, never awk assignments.
# usage: bind-source.sh MODEL SOURCE json|yaml
set -eu
[ $# = 3 ] || exit 2
model=$1;source=$2;format=$3
case "$format" in json|yaml);;*)exit 2;;esac
[ -f "$model" ] && [ ! -L "$model" ] && [ -r "$model" ] && [ -f "$source" ] && [ ! -L "$source" ] && [ -r "$source" ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/model-source.XXXXXX")
finished=0
trap 'rc=$?;rm -rf "$w";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$model" "$w/model" || exit 2
tr -d '\000' < "$w/model" > "$w/nonul" || exit 2
cmp -s "$w/model" "$w/nonul" || exit 2
LC_ALL=C awk -f "$SELF/validate.awk" "$w/model" || exit 2
shasum -a 256 < "$source" > "$w/hash" || exit 2
read -r digest rest < "$w/hash" || exit 2
{
 printf 'source-file\t'
 printf '%s' "$source" | sh "$SELF/../format.sh" encode || exit 2
 printf '\nsource-sha256\t%s\nformat\t%s\n' "$digest" "$format"
} > "$w/expected"
if ! LC_ALL=C awk -F '\t' '
 FILENAME==ARGV[1] {expected[$1]=$2;n++;next}
 $1=="identity" {ids++;if(NF!=3 || !($2 in expected) || seen[$2]++ || $3!=expected[$2])bad=1}
 END{exit bad || n!=3 || ids!=3 || seen["source-file"]!=1 || seen["source-sha256"]!=1 || seen["format"]!=1 ? 2 : 0}
' "$w/expected" "$w/model";then
 echo 'structured-model-source: model does not match the requested source path, bytes and format' >&2
 exit 2
fi
finished=1
