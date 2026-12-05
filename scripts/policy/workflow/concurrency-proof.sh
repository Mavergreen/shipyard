#!/bin/sh
# platform: host-agnostic
# usage: concurrency-proof.sh --model TYPED_MODEL | --source WORKFLOW
# spec: tests/policy-release-concurrency-test.sh and tests/check-family-conventions-1-test.sh -- both entry points verify the complete native queue proof and independently check its catalog.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -eq 2 ] && [ -f "$2" ] && [ ! -L "$2" ] || exit 2
mode=$1;input=$2
case "$mode" in --model|--source);;*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/queue-proof.XXXXXX")
finished=0
trap 'rc=$?;rm -rf "$w";[ "$finished" = 1 ] || exit 2;exit "$rc"' EXIT
if [ "$mode" = --source ]; then
 model=$w/model
 sh "$SELF/model.sh" read "$input" --out "$model" &&
  sh "$SELF/../structured/bind-source.sh" "$model" "$input" yaml || exit 2
else
 model=$input
fi
if ! sh "$SELF/model.sh" concurrency --catalog --model "$model" --out "$w/catalog"; then
 echo 'release concurrency event coverage is unavailable' >&2
 exit 2
fi
rc=0
sh "$SELF/model.sh" concurrency --model "$model" --out "$w/proof" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
shasum -a 256 < "$model" > "$w/hash"
read -r model_hash rest < "$w/hash"
source_hash=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$model")
shasum -a 256 < "$w/catalog" > "$w/hash"
read -r catalog_hash rest < "$w/hash"
if ! awk -F '\t' -v model_hash="$model_hash" -v source_hash="$source_hash" '
     $1=="identity" && $2=="model-sha256" && $3==model_hash {model++}
     $1=="identity" && $2=="source-sha256" && $3==source_hash {source++}
     END {exit model!=1 || source!=1}
   ' "$w/catalog" ||
   ! sh "$SELF/../format.sh" validate "$w/proof" ||
   ! awk -v catalog_hash="$catalog_hash" -v expected_exit="$rc" -f "$SELF/concurrency-result.awk" "$w/catalog" "$w/proof"; then
 echo 'release concurrency proof is incomplete or unbound' >&2
 exit 2
fi
if [ "$mode" = --source ]; then
 sh "$SELF/../structured/bind-source.sh" "$model" "$input" yaml || exit 2
fi
cat "$w/proof"
finished=1
exit "$rc"
