#!/bin/sh
# platform: host-agnostic
#   usage: build-info.sh <outfile> key=value [key=value ...]
#          Keys are free-form; conformance compares any key that appears in more than one variant,
#          except the ones that are SUPPOSED to differ (variant, arch, prefix, pkg, identifier).
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact
#       conformance", "Record what a variant was built FROM" -- the artifacts cannot answer this on
#       their own (golang's native .pkg carries the CA bundle and the legacy-support shim, its cross
#       .pkg legitimately does not); "both variants used the same shim" is a claim about inputs,
#       knowable only at build time, so this writes them down rather than reconstructing them later.
set -eu
out="${1:?build-info: output file required}"; shift
[ "$#" -gt 0 ] || { echo "build-info: at least one key=value required" >&2; exit 2; }
case "$out" in /*);;*)out=$PWD/$out;;esac
# spec: tests/policy-variant-inputs-test.sh -- validate every input before replacing the declared build record.
w=$(mktemp -d "${out%/*}/.build-info.XXXXXX") || exit 2
finished=0
trap 'status=$?; rm -rf "$w"; if [ "$status" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$status"' EXIT
: > "$w/record"
for kv in "$@"; do
  case "$kv" in
    *=*) : ;;
    *) echo "build-info: '$kv' is not key=value" >&2; exit 2 ;;
  esac
  k="${kv%%=*}"; v="${kv#*=}"
  case "$k" in
    ''|[!a-z]*|*[!a-z0-9_]*) echo "build-info: invalid key '$k'" >&2;exit 2;;
  esac
  [ -n "$v" ] || { echo "build-info: '$k' requires a value" >&2;exit 2; }
  # spec: scripts/artifact-facts.sh -- a value with whitespace would break the whitespace-delimited
  #       fact stream downstream.
  v=$(printf '%s' "$v" | LC_ALL=C tr -s '[:space:]' '_') || exit 2
  printf '%s=%s\n' "$k" "$v" >> "$w/record" || exit 2
done
LC_ALL=C awk -F= '{if(seen[$1]++) {print "build-info: duplicate key " $1 > "/dev/stderr";bad=1}} END{exit bad ? 2 : 0}' "$w/record" || exit 2
LC_ALL=C sort "$w/record" > "$w/sorted" || exit 2
[ ! -d "$out" ] && [ ! -L "$out" ] || { echo "build-info: $out must be a regular file" >&2;exit 2; }
mv -f "$w/sorted" "$out" || exit 2
finished=1
