#!/bin/sh
# platform: host-agnostic
# spec: tests/check-family-conventions-2-test.sh -- inspect executable release steps from the native YAML model.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" = 1 ] && [ -f "$1" ] && [ ! -L "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-wiring.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/workflow/model.sh" read "$1" --out "$w/model" || exit 2
LC_ALL=C awk -v all_runners=1 -v emit_step_paths=1 -f "$SELF/workflow/launcher-runs.awk" "$w/model" > "$w/sites" || exit 2
LC_ALL=C awk -v selected_shell_sites=1 -f "$SELF/workflow/notes-wiring.awk" "$w/sites" "$w/model"
