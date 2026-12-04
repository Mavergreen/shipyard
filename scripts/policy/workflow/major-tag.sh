#!/bin/sh
# platform: host-agnostic
#   usage: major-tag.sh --workflow FILE
# spec: tests/move-major-tag-test.sh -- verify the shared Git writer's workflow wiring without performing any write.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 2 ] && [ "$1" = --workflow ] && [ -f "$2" ] && [ ! -L "$2" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-major-tag.XXXXXX");trap 'rm -rf "$w"' EXIT
cp "$2" "$w/workflow"
status=0
if ! sh "$SELF/model.sh" read "$w/workflow" --out "$w/model" > "$w/reader-output" 2> "$w/error" ||
   ! sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/workflow" yaml 2>> "$w/error";then
 status=2;why=$(cat "$w/error")
else
 awk -f "$SELF/major-tag.awk" "$w/model" > "$w/result" 2> "$w/error" || status=$?
 if [ "$status" = 0 ] && [ -s "$w/result" ];then
  why=$(cat "$w/result")
 else
  [ "$status" = 1 ] || status=2
  why=$(cat "$w/error")
 fi
fi
if ! cmp -s "$2" "$w/workflow";then
 status=2;why='source changed during moving tag inspection'
fi
case "$status" in 0)verdict=pass;remedy=-;;1)verdict=fail;remedy='restore the shared publication dependency and tag writer';;
 *)verdict=blocked;remedy='restore complete unchanged release workflow source';;esac
[ -n "$why" ] || why='the moving tag inspection produced no evidence'
shasum -a 256 < "$w/workflow" > "$w/hash"
read -r hash rest < "$w/hash"
printf 'schema\tshipyard-policy/v1\nidentity\tworkflow-source-sha256\t%s\n' "$hash"
printf 'result\tmoving-tag-after-publish\t%s\tmajor-tag\t%s\t%s\nend\t2\n' \
 "$verdict" "$(printf '%s' "$why" | sh "$SELF/../format.sh" encode)" "$remedy"
exit "$status"
