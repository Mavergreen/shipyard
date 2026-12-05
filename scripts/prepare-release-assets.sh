#!/bin/sh
# platform: host-agnostic
#   usage: prepare-release-assets.sh CALLER_CHECKOUT DIST NOTES VERSION required|none true|false
#          A full producer context supplies PUBLISHER_RELEASE_PLAN, PUBLISHER_BEFORE_EVIDENCE and PUBLISHER_FINAL_EVIDENCE.
# spec: tests/policy-publisher-assets-test.sh -- validate notes and publish the exact checked asset paths to GitHub Actions.
set -eu
[ "$#" = 6 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
caller=$1;dist=${2%/};notes=$3;version=$4;assets=$5;checksums=$6
[ -n "$dist" ] && [ -n "$notes" ] && [ -n "${GITHUB_OUTPUT:-}" ] || exit 2
case "$assets" in
 required)set -- ;;
 none)
  sh "$SELF/check-release-assets-declaration.sh" "$caller"
  set -- --notes-only ;;
 *)printf '::error::assets must be required or none\n' >&2;exit 1;;
esac
case "$checksums" in
 true|false) ;;
 *)printf '::error::checksums must be true or false\n' >&2;exit 1;;
esac
files=$(sh "$SELF/release-assets.sh" "$@" "$dist" "$notes")
sh "$SELF/check-release-notes.sh" "$dist/$notes" "$version"

if [ -n "${PUBLISHER_FINAL_BYTE_REPLAY:-}" ];then
 [ "$assets" = required ] || { printf '::error::Final-byte replay requires release assets\n' >&2;exit 1; }
 [ -z "${PUBLISHER_RELEASE_PLAN:-}${PUBLISHER_BEFORE_EVIDENCE:-}${PUBLISHER_FINAL_EVIDENCE:-}" ] ||
  { printf '::error::Final-byte replay does not accept independent evidence paths\n' >&2;exit 1; }
 sh "$SELF/policy/regular-output-tree.sh" "$PUBLISHER_FINAL_BYTE_REPLAY" ||
  { printf '::error::Provide a complete final-byte replay bundle\n' >&2;exit 1; }
 for entry in "$PUBLISHER_FINAL_BYTE_REPLAY"/* "$PUBLISHER_FINAL_BYTE_REPLAY"/.[!.]* "$PUBLISHER_FINAL_BYTE_REPLAY"/..?*;do
  [ -e "$entry" ] || continue
  case "${entry##*/}" in plan.tsv|before|final);;*)printf '::error::Unexpected final-byte replay bundle entry\n' >&2;exit 1;;esac
 done
 PUBLISHER_RELEASE_PLAN=$PUBLISHER_FINAL_BYTE_REPLAY/plan.tsv
 PUBLISHER_BEFORE_EVIDENCE=$PUBLISHER_FINAL_BYTE_REPLAY/before
 PUBLISHER_FINAL_EVIDENCE=$PUBLISHER_FINAL_BYTE_REPLAY/final
 [ -f "$PUBLISHER_RELEASE_PLAN" ] && [ -d "$PUBLISHER_BEFORE_EVIDENCE" ] && [ -d "$PUBLISHER_FINAL_EVIDENCE" ] ||
  { printf '::error::Provide a complete final-byte replay bundle\n' >&2;exit 1; }
 export PUBLISHER_RELEASE_PLAN PUBLISHER_BEFORE_EVIDENCE PUBLISHER_FINAL_EVIDENCE
fi

checksum=;needs_snapshot=$checksums
newline='
'
case "$files$newline" in *".pkg$newline"*|*".xml$newline"*)needs_snapshot=true;;esac
[ -z "${PUBLISHER_RELEASE_PLAN:-}${PUBLISHER_BEFORE_EVIDENCE:-}${PUBLISHER_FINAL_EVIDENCE:-}" ] || needs_snapshot=true
if [ "$needs_snapshot" = true ] && [ -n "$files" ];then
 scratch=$(mktemp -d "${TMPDIR:-/tmp}/prepare-release-assets.XXXXXX")
 pending_checksum=
 trap 'rm -rf "$scratch";[ -z "$pending_checksum" ] || rm -f "$pending_checksum"' EXIT
 checksum=$scratch/SHA256SUMS
 expected=$(printf '%s\n' "$files" | while IFS= read -r file;do printf '%s\n' "${file#"$dist"/}";done)
 write_checksums() (
  cd "$dist" || exit 1
  while IFS= read -r file;do shasum -a 256 -- "$file" || exit 1;done
 )
 printf '%s\n' "$expected" | write_checksums > "$checksum"
fi

# spec: tests/policy-publisher-artifact-coherence-test.sh -- checksums verify the selected assets after their package/feed subject agreement has been measured.
if [ -n "$files" ];then
 notes_checksum=$(shasum -a 256 < "$dist/$notes")
 printf '%s\n' "$files" | sh "$SELF/policy/publisher-artifact-coherence.sh" "$caller" "$version" "${GITHUB_REPOSITORY:-}" "$dist/$notes"
 [ "$notes_checksum" = "$(shasum -a 256 < "$dist/$notes")" ] ||
  { printf '::error::The selected release body changed during verification\n' >&2;exit 1; }
fi
if [ -n "$checksum" ];then
 if ! (cd "$dist" && shasum -a 256 -c "$checksum");then
  printf '::error::SHA256SUMS does not verify the selected asset bytes\n' >&2;exit 1
 fi
 actual=$(sed 's/^[0-9a-f]*  //' "$checksum")
 if [ "$actual" != "$expected" ];then
  printf '::error::SHA256SUMS does not list exactly the assets supplied to the publisher\n' >&2;exit 1
 fi
 if [ "$checksums" = true ];then
  pending_checksum=$(mktemp "$dist/.SHA256SUMS.XXXXXX")
  cp "$checksum" "$pending_checksum"
  mv -f "$pending_checksum" "$dist/SHA256SUMS"
  pending_checksum=
  files="$files
$dist/SHA256SUMS"
 fi
fi
printf '=== assets ===\n%s\n=== body ===\n' "$files"
cat "$dist/$notes"
printf 'files<<EOF\n%s\nEOF\n' "$files" >> "$GITHUB_OUTPUT"
