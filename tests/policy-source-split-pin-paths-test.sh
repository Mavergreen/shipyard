#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/source-inputs.sh -- split archive manifest paths follow the source declaration grammar.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/split-pin-paths.XXXXXX")
trap 'rm -rf "$w"' EXIT
hash=$(printf '%064d' 0)

run() {
 want=$1; mode=$2; checksum_file=$3; version_file=$4; rc=0
 {
  printf 'schema\tshipyard-sources/v1\nidentity\ttree-profile\tshipyard-tree/v1\n'
  for key in source-snapshot-sha256 inputs-sha256 decisions-sha256;do
   printf 'identity\t%s\t%s\n' "$key" "$hash"
  done
  printf 'source\twidget\t%s\t%s\t%s\n' "$hash" "$mode" "$hash"
  printf 'release-pin\twidget\t%s\t%s\thttps://example.invalid/widget-1.2.3.tar.gz\t1.2.3\t%s\twidget-1.2.3\n' "$checksum_file" "$hash" "$hash"
  if [ "$mode" = release-archive-split ];then
   printf 'release-version-pin\twidget\t%s\t%s\nend\t7\n' "$version_file" "$hash"
  else
   printf 'end\t6\n'
  fi
 } > "$w/manifest"
 sh "$here/scripts/policy/source-inputs.sh" validate-manifest "$w/manifest" || rc=$?
 if [ "$rc" != "$want" ];then
  printf 'FAIL: mode %s with checksum path [%s] and version path [%s] returned %s, expected %s\n' \
   "$mode" "$checksum_file" "$version_file" "$rc" "$want" >&2
  exit 1
 fi
}

run 0 release-archive 'pins/widget release.pin' -
run 0 release-archive-split components/widget/sha256 UPSTREAM_VERSION
for path in components/../sha256 ./UPSTREAM_VERSION /UPSTREAM_VERSION components//sha256 - '' components/widget%09/sha256;do
 run 2 release-archive-split "$path" UPSTREAM_VERSION
 run 2 release-archive-split components/widget/sha256 "$path"
done
printf 'PASS: policy-source-split-pin-paths\n'
