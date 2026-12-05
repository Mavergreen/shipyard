#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/plugin-install-user.md -- an enabled repository setting alone is not installation evidence.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-plugin-install.XXXXXX");trap 'rm -rf "$w"' EXIT
file=$w/plugins.json
run() {
 want=$1
 fixture=$2
 printf '%s\n' "$fixture" > "$file"
 rc=0
 sh "$scripts/policy/plugin-install.sh" "$file" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/out" "$w/error"; exit 1; }
}
good='{"id":"mavergreen@mavergreen","scope":"user","enabled":true,"version":"988445fa","installPath":"/fixture/reviewed-cache"}'
project='{"id":"mavergreen@mavergreen","scope":"project","enabled":true,"version":"old","installPath":"/fixture/project"}'
run 0 "[$good]"
run 0 "[$good,{\"id\":\"cc-plugin-privacy@builtin\",\"scope\":\"user\",\"enabled\":true}]"
run 1 '[]'
run 1 "[$project]"
run 1 "[$good,$project]"
run 1 '[{"id":"mavergreen@mavergreen","scope":"user","enabled":false,"version":"old","installPath":"/fixture/cache"}]'
run 2 "[$good,$good]"
run 2 '[{"id":"mavergreen@mavergreen","scope":"user","enabled":true,"version":"old"}]'
run 2 '[null]'
run 2 '{"enabledPlugins":{"mavergreen@mavergreen":true}}'
run 2 '[{"id":"mavergreen@mavergreen","scope":"user",'
printf 'PASS: policy-plugin-install\n'
