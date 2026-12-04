#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-release-inputs-test.sh -- resolve version facts through the existing authority with frozen metadata and source-bound refs.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
SCRIPTS=$(CDPATH='' cd "$SELF/.." && pwd -P)
root=;snapshot=;product=;event=;local_release=false;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in
  --root)root=$2;;--snapshot)snapshot=$2;;--product)product=$2;;--event)event=$2;;--local-release)local_release=$2;;--out)out=$2;;*)exit 2;;
 esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
printf '%s\n' "$product" | awk '/^[a-z0-9][a-z0-9-]*$/ {ok=1} END{exit !ok}' || exit 2
case "$event" in push|pull_request|workflow_dispatch|repository_dispatch|schedule);;*)exit 2;;esac
case "$local_release" in true|false);;*)exit 2;;esac
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/release-inputs.XXXXXX");w=$(CDPATH='' cd "$w" && pwd -P);pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
fail() { printf 'release-inputs: %s\n' "$1" >&2;exit 2; }
hash_file() { shasum -a 256 < "$1" > "$w/hash";read -r digest rest < "$w/hash";printf '%s\n' "$digest"; }
# spec: tests/policy-release-inputs-test.sh -- bind the whole trusted helper tree so newly introduced helper dependencies cannot be omitted.
helpers=$(sh "$SELF/helper-digest.sh")
code=$(sh "$SELF/code-digest.sh")
cp "$snapshot" "$w/snapshot"
sh "$SELF/format.sh" validate "$w/snapshot" || exit 2
sh "$SELF/snapshot.sh" --root "$root" --out "$w/current" || exit 2
cmp -s "$w/snapshot" "$w/current" || fail 'source snapshot is stale'
mkdir "$w/metadata" "$w/bin" "$w/tmp"
sh "$SELF/freeze-input.sh" "$root" "$w/snapshot" INGREDIENTS.md "$w/metadata/INGREDIENTS.md" || fail 'tracked version declaration is unavailable'
sh "$SCRIPTS/versioning.sh" --root "$w/metadata" --product "$product" > "$w/declaration" || fail 'version declaration is unsupported'
scheme=$(cut -f1 "$w/declaration");upfile=$(cut -f2 "$w/declaration")
case "$scheme" in port|counter|semver|self-upstream-date|date-semver);;*)fail 'version scheme is unsupported';;esac
freeze_metadata() {
 metadata_path=$1
 case "$metadata_path" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*)fail 'unsafe version metadata path';;esac
 metadata_encoded=$(printf '%s' "$metadata_path" | sh "$SELF/format.sh" encode)
 mkdir -p "$w/metadata/$(dirname "$metadata_path")"
 sh "$SELF/freeze-input.sh" "$root" "$w/snapshot" "$metadata_encoded" "$w/metadata/$metadata_path" --allow-candidate || fail "version metadata is unavailable in the source snapshot: $metadata_encoded"
}
case "$scheme" in
 port|counter)
  [ -n "$upfile" ] || upfile=UPSTREAM_VERSION
  freeze_metadata "$upfile";;
 self-upstream-date|date-semver)
  caller=.github/workflows/repackage-on-ingredient-bump.yml
  if awk -F '\t' -v path="$caller" '$1=="subject" && $2==path {found=1} END{exit !found}' "$w/snapshot" ||
     [ -e "$root/$caller" ] || [ -L "$root/$caller" ];then
   freeze_metadata "$caller"
  fi;;
 semver)
  awk -F '\t' '$1=="subject" && ($2=="release-notes" || index($2,"release-notes/")==1) {print $2}' "$w/snapshot" > "$w/notes-paths"
  while IFS= read -r metadata_encoded;do
   metadata_path=$(printf '%s' "$metadata_encoded" | sh "$SELF/format.sh" decode)
   freeze_metadata "$metadata_path"
  done < "$w/notes-paths"
  for metadata_path in "$root/release-notes/next/kind" "$root/release-notes"/*/kind "$root/release-notes/$product/next/kind" "$root/release-notes/$product"/*/kind;do
   if [ -e "$metadata_path" ] || [ -L "$metadata_path" ];then
    metadata_relative=${metadata_path#"$root/"}
    metadata_encoded=$(printf '%s' "$metadata_relative" | sh "$SELF/format.sh" encode)
    sh "$SELF/freeze-input.sh" "$root" "$w/snapshot" "$metadata_encoded" "$w/kind-check" --allow-candidate || fail 'an active version kind is absent from the source snapshot'
    rm "$w/kind-check"
   fi
  done
  if [ -e "$w/metadata/release-notes" ] && [ ! -d "$w/metadata/release-notes" ];then fail 'release-notes must be a metadata directory';fi
  if [ -d "$root/release-notes/$product" ] && [ ! -d "$w/metadata/release-notes/$product" ];then fail 'product-specific notes directory has no captured metadata';fi;;
esac
for hook in build/derive-upstream-version.sh scripts/derive-upstream-version.sh;do
 present=$(awk -F '\t' -v path="$hook" '$1=="subject" && $2==path && $7=="tracked" {print $3}' "$w/snapshot")
 [ -n "$present" ] || continue
 mkdir -p "$w/metadata/$(dirname "$hook")"
 sh "$SELF/freeze-input.sh" "$root" "$w/snapshot" "$hook" "$w/metadata/$hook" || fail 'tracked derivation metadata is unavailable'
done
# spec: tests/policy-release-inputs-test.sh -- exclude the candidate repository and relative entries from the child tool path.
trusted_path=;old_ifs=$IFS;IFS=:
for directory in $PATH;do
 case "$directory" in /*);;*)continue;;esac
 directory=$(CDPATH='' cd "$directory" 2>/dev/null && pwd -P) || continue
 case "$directory/" in "$root/"*)continue;;esac
 trusted_path=${trusted_path:+$trusted_path:}$directory
done
IFS=$old_ifs
[ -n "$trusted_path" ] && [ -x "$SELF/version-git.sh" ] || exit 2
ln -s "$SELF/version-git.sh" "$w/bin/git"
# spec: tests/policy-release-inputs-test.sh -- observed refs/history and the version authority use the same minimal Git environment.
source_git() {
 env -i PATH="$trusted_path" LC_ALL=C TZ=UTC TMPDIR="$w/tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null sh "$SELF/git-read.sh" "$root" "$@"
}
source_git version-refs > "$w/tags-before" || fail 'release tags cannot be observed'
source_git version-history > "$w/history-before" || fail 'release history cannot be observed'
mode=$(env -i PATH="$trusted_path" GITHUB_EVENT_NAME="$event" LOCAL_RELEASE="$local_release" sh "$SCRIPTS/release-mode.sh") || exit 2
: > "$w/git-errors"
# spec: tests/policy-release-inputs-test.sh -- discarded Git errors in legacy helpers still invalidate the enclosing pure operation.
env -i PATH="$w/bin:$trusted_path" LC_ALL=C TZ=UTC TMPDIR="$w/tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null MAVERICKS_ROOT="$w/metadata" SHIPYARD_VERSION_SOURCE_ROOT="$root" SHIPYARD_VERSION_METADATA_ROOT="$w/metadata" SHIPYARD_VERSION_READER="$SELF/git-read.sh" SHIPYARD_VERSION_REAL_PATH="$trusted_path" SHIPYARD_VERSION_GIT_ERRORS="$w/git-errors" sh "$SCRIPTS/release-version.sh" --root "$w/metadata" --product "$product" --mode "$mode" --no-derive --metadata-out "$w/version-metadata" > "$w/version" 2> "$w/version-error" || fail 'prepared version authority failed'
[ ! -s "$w/git-errors" ] || fail 'version authority suppressed a Git observation failure'
[ "$(wc -l < "$w/version" | tr -d ' ')" = 1 ] || fail 'version authority did not return exactly one version'
version=$(cat "$w/version")
printf '%s\n' "$version" | awk '/^[A-Za-z0-9][A-Za-z0-9._+-]*$/ {ok=1} END{exit !ok}' || fail 'version contains unsupported characters'
sh "$SELF/format.sh" validate "$w/version-metadata" || fail 'version authority returned malformed metadata'
awk -F '\t' -v scheme="$scheme" -v mode="$mode" -v version="$version" '
 $1=="identity" {if(seen[$2]++) bad=1;v[$2]=$3;n++}
 $1!="identity" && $1!="schema" && $1!="end" {bad=1}
 END {exit (bad || n!=5 || v["scope"]!="release-version-result" || v["scheme"]!=scheme || v["mode"]!=mode || v["version"]!=version || (scheme=="port" ? v["release"]!~/^(yes|no)$/ : v["release"]!="not-applicable")) ? 2 : 0}
' "$w/version-metadata" || fail 'version metadata does not match the single version calculation'
release=$(awk -F '\t' '$1=="identity" && $2=="release" {print $3}' "$w/version-metadata")
source_git version-refs > "$w/tags-after" || exit 2
cmp -s "$w/tags-before" "$w/tags-after" || fail 'release tags changed during version resolution'
source_git version-history > "$w/history-after" || exit 2
cmp -s "$w/history-before" "$w/history-after" || fail 'release history changed during version resolution'
sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/snapshot" "$w/after" || fail 'source changed during version resolution'
[ "$helpers" = "$(sh "$SELF/helper-digest.sh")" ] && [ "$code" = "$(sh "$SELF/code-digest.sh")" ] || fail 'trusted implementation changed during version resolution'
printf 'schema\tshipyard-policy/v1\n' > "$w/facts"
identity() { printf 'identity\t%s\t' "$1" >> "$w/facts";printf '%s' "$2" | sh "$SELF/format.sh" encode >> "$w/facts";printf '\n' >> "$w/facts"; }
identity scope prepared-release-version-facts
identity source-snapshot-sha256 "$(hash_file "$w/snapshot")"
identity git-refs-sha256 "$(hash_file "$w/tags-before")"
identity git-history-sha256 "$(hash_file "$w/history-before")"
identity helper-tree-sha256 "$helpers"
identity policy-code-sha256 "$code"
identity product "$product"
identity scheme "$scheme"
identity event "$event"
identity local-release "$local_release"
identity version-mode "$mode"
identity release-version "$version"
identity release "$release"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/facts")" >> "$w/facts"
sh "$SELF/format.sh" validate "$w/facts" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/facts" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
