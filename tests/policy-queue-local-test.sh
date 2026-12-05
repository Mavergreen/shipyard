#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/queue-local.md -- bind the published plugin to its required issue and pull request permission hook.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-queue-local.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir "$r"
git -C "$r" init -q
plugin=$r/claude-plugins/mavergreen
mkdir -p "$r/tests" "$r/.claude-plugin" "$plugin/.claude-plugin" "$plugin/hooks"
source_plugin=$here/claude-plugins/mavergreen
cp "$here/.claude-plugin/marketplace.json" "$r/.claude-plugin/"
cp "$source_plugin/.claude-plugin/plugin.json" "$plugin/.claude-plugin/"
cp "$source_plugin/hooks/hooks.json" "$source_plugin/hooks/work-items-go-in-the-queue.sh" "$plugin/hooks/"
cp "$here/tests/work-items-hook-test.sh" "$r/tests/"
cp "$plugin/hooks/hooks.json" "$w/hooks"
cp "$plugin/hooks/work-items-go-in-the-queue.sh" "$w/handler"
cp "$r/.claude-plugin/marketplace.json" "$w/marketplace"
run() {
 name=$1;outcome=$2;detail=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/queue-local.sh" queue-local --root "$r" --snapshot "$w/$name.snapshot" > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$outcome" -v detail="$detail" '
  $1=="result" && $2=="queue-local" && $3==want && index($5,detail) {matches++}
  END{exit matches!=1}
 ' "$w/$name.report" || { cat "$w/$name.report";printf 'FAIL: %s expected %s and %s\n' "$name" "$outcome" "$detail";exit 1; }
}
run consumer not-applicable 'plugin provider'
git -C "$r" remote add origin https://github.com/Mavergreen/shipyard
run plugin-wiring pass 'PreToolUse permission hook'
sed 's|./claude-plugins/mavergreen|./different|' "$w/marketplace" > "$r/.claude-plugin/marketplace.json"
run marketplace-source fail 'marketplace'
cp "$w/marketplace" "$r/.claude-plugin/marketplace.json"
sed 's/PreToolUse/PostToolUse/' "$w/hooks" > "$plugin/hooks/hooks.json"
run wrong-event fail 'PreToolUse'
awk '/"matcher"/ {print "        \"if\": \"false\","} {print}' "$w/hooks" > "$plugin/hooks/hooks.json"
run guarded-hook fail 'PreToolUse'
sed 's/"type": "command"/"type": "command", "async": true/' "$w/hooks" > "$plugin/hooks/hooks.json"
run asynchronous-hook fail 'PreToolUse'
cp "$w/hooks" "$plugin/hooks/hooks.json"
sed 's/"permissionDecision":"ask"/"permissionDecision":"allow"/' "$w/handler" > "$plugin/hooks/work-items-go-in-the-queue.sh"
run auto-approval fail 'express permission'
cp "$w/handler" "$plugin/hooks/work-items-go-in-the-queue.sh"
rm "$r/tests/work-items-hook-test.sh"
run missing-hook-suite fail 'hook regression suite'
printf 'PASS: policy-queue-local\n'
