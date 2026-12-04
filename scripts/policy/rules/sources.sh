#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-prepared-sources-test.sh -- reobserve prepared bytes and provenance before accepting operation evidence.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
id=${1:-}; [ $# -gt 0 ] && shift
ROOT=.; SNAPSHOT=; PREPARED=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --root) ROOT=$2 ;; --snapshot) SNAPSHOT=$2 ;; --prepared) PREPARED=$2 ;; --kind) : ;; *) exit 2 ;; esac; shift 2
done
case "$id" in source-inputs-verified|source-provenance-complete|patches-applied-once) ;; *) exit 2 ;; esac
w="$(mktemp -d "${TMPDIR:-/tmp}/source-rule.XXXXXX")"; finished=0
trap 'rc=$?; rm -rf "$w"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
status=pass; observed='prepared sources match complete verified operation evidence'; remedy=-
if [ ! -d "$PREPARED" ] || [ -L "$PREPARED" ] || [ ! -f "$PREPARED/.shipyard-sources.tsv" ] || [ -L "$PREPARED/.shipyard-sources.tsv" ]; then
  status=blocked; observed='prepared tree or complete manifest is unavailable'; remedy='run prepare-product-sources.sh into a new output'
elif ! cp "$PREPARED/.shipyard-sources.tsv" "$w/manifest" || ! sh "$SELF/source-inputs.sh" validate-manifest "$w/manifest"; then
  status=blocked; observed='source manifest is malformed or incomplete'; remedy='regenerate complete evidence through the shared preparation operation'
else
  shasum -a 256 < "$SNAPSHOT" > "$w/snapshot-hash" || exit 2
  read -r actual rest < "$w/snapshot-hash" || exit 2
  expected="$(awk -F '\t' '$1=="identity" && $2=="source-snapshot-sha256" {print $3}' "$w/manifest")"
  if [ "$actual" != "$expected" ]; then
    status=fail; observed='source inputs changed after preparation'; remedy='prepare the current complete input snapshot again'
  else
    tab="$(printf '\t')"
    awk -F '\t' '$1=="source" {print $2 "\t" $5}' "$w/manifest" > "$w/sources" || exit 2
    while IFS="$tab" read -r name expected; do
      if [ ! -d "$PREPARED/$name" ] || [ -L "$PREPARED/$name" ]; then
        status=fail; observed="prepared source is missing or substituted: $name"; remedy='regenerate prepared sources'; break
      fi
      if ! actual="$(sh "$SELF/tree-digest.sh" "$PREPARED/$name")"; then
        status=blocked; observed="cannot inspect prepared source: $name"; remedy='restore readable supported source inputs'; break
      fi
      if [ "$actual" != "$expected" ]; then
        status=fail; observed="prepared bytes changed: $name"; remedy='prepare sources again instead of editing prepared output'; break
      fi
    done < "$w/sources"
    for entry in "$PREPARED"/* "$PREPARED"/.[!.]* "$PREPARED"/..?*; do
      [ -e "$entry" ] || [ -L "$entry" ] || continue
      name=${entry##*/}
      case "$name" in .shipyard-sources.tsv|.shipyard-provenance.txt) continue ;; esac
      if ! awk -F '\t' -v name="$name" '$1=="source" && $2==name {found=1} END {exit !found}' "$w/manifest"; then
        status=fail; observed="unaccounted prepared input: $name"; remedy='declare and verify every prepared source'
      fi
    done
  fi
  if [ "$status" = pass ] && [ "$id" = patches-applied-once ]; then
    checked=0
    while IFS="$tab" read -r name expected; do
      awk -F '\t' -v source="$name" '
        $1=="patch" && $2==source {printf "%s  %08d.patch\n", $4, $5}
      ' "$w/manifest" > "$w/expected-patches" || exit 2
      [ -s "$w/expected-patches" ] || continue
      checked=1
      receipt=$PREPARED/$name/.mavergreen-patches
      if [ ! -f "$receipt" ] || [ -L "$receipt" ] || ! cmp -s "$w/expected-patches" "$receipt"; then
        status=fail; observed="patch receipt does not match the declared ordered set: $name"
        remedy='prepare the current source and patch inputs again'; break
      fi
    done < "$w/sources"
    if [ "$checked" = 0 ]; then
      status=not-applicable; observed='no prepared source declares patches'
    fi
  fi
  if [ "$status" = pass ] && [ "$id" = source-provenance-complete ]; then
    if ! sh "$SELF/../source-provenance.sh" --manifest "$w/manifest" --out "$w/derived"; then
      status=blocked; observed='source provenance could not be derived'; remedy='restore the trusted provenance renderer'
    elif [ ! -f "$PREPARED/.shipyard-provenance.txt" ] || [ -L "$PREPARED/.shipyard-provenance.txt" ] || ! cmp -s "$w/derived" "$PREPARED/.shipyard-provenance.txt"; then
      status=fail; observed='provenance omits or changes verified inputs'; remedy='derive provenance from the complete operation manifest'
    fi
  fi
fi
encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
printf 'schema\tshipyard-policy/v1\nresult\t%s\t%s\t%s\t%s\t%s\nend\t1\n' "$id" "$status" "$(encode "$PREPARED")" "$(encode "$observed")" "$(encode "$remedy")"
finished=1
