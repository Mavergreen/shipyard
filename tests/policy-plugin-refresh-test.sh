#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/plugin-refresh.md -- publishing catalog or plugin metadata may not pin the family skill.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-plugin-refresh.XXXXXX");trap 'rm -rf "$w"' EXIT
repo=$w/repo
policy_fixture "$repo"
catalog=$repo/.claude-plugin/marketplace.json
manifest=$repo/claude-plugins/mavergreen/.claude-plugin/plugin.json
mkdir -p "${catalog%/*}" "${manifest%/*}"
catalog_source='{"name":"mavergreen","plugins":[{"name":"mavergreen","source":"./claude-plugins/mavergreen"}]}'
manifest_source='{"name":"mavergreen","author":{"name":"Example","version":"author note"}}'
run() {
  want=$1
  git -C "$repo" add -A
  rm -f "$w/snapshot"
  sh "$here/scripts/policy/snapshot.sh" --root "$repo" --out "$w/snapshot"
  sh "$here/scripts/policy/rules/plugin-refresh.sh" plugin-refresh --root "$repo" --snapshot "$w/snapshot" > "$w/result"
  sh "$here/scripts/policy/format.sh" validate "$w/result"
  awk -F '\t' -v want="$want" '$1=="result" && $2=="plugin-refresh" && $3==want {found++} END{exit found!=1}' "$w/result" ||
    { cat "$w/result"; exit 1; }
  ordinary=0
  (cd "$repo" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || ordinary=$?
  case "$want" in fail|blocked) expected=1;; *) expected=0;; esac
  [ "$ordinary" = "$expected" ] || {
    printf 'FAIL: ordinary plugin-refresh %s returned %s, expected %s\n' "$want" "$ordinary" "$expected"
    cat "$w/ordinary"; exit 1
  }
  if [ "$expected" = 1 ]; then
    awk -F '\t' '$1=="result" && $2=="plugin-refresh" {print $5}' "$w/result" > "$w/diagnostic"
    grep -F -q -f "$w/diagnostic" "$w/ordinary"
  fi
}
run not-applicable
printf '%s\n' "$catalog_source" > "$catalog"
printf '%s\n' "$manifest_source" > "$manifest"
run pass
printf '%s\n' '{"name":"mavergreen","version":null}' > "$manifest"
run fail
grep -qF 'claude-plugins/mavergreen/.claude-plugin/plugin.json' "$w/result"
printf '%s\n' "$manifest_source" > "$manifest"
printf '%s\n' '{"name":"mavergreen","plugins":[{"name":"mavergreen","source":"./claude-plugins/mavergreen","version":"1.2.3"}]}' > "$catalog"
run fail
grep -qF '.claude-plugin/marketplace.json' "$w/result"
printf '%s\n' "$catalog_source" > "$catalog"
rm "$manifest"
run blocked
printf '%s\n' '{"name":"example","plugins":[{"name":"unrelated","version":"1.2.3"}]}' > "$catalog"
run not-applicable
printf 'PASS: policy-plugin-refresh\n'
