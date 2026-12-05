#!/bin/sh
# platform: host-agnostic
# spec: tests/check-family-conventions-9-test.sh -- inspect release version derivation at executable shell command positions.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" = 1 ] && [ -f "$1" ] && [ ! -L "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/release-version-programs.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/workflow/model.sh" read "$1" --out "$w/model" || exit 2
awk -v history=1 -v version_source=1 -f "$SELF/workflow/wrapper-invocations.awk" "$w/model" > "$w/steps" || exit 2
tab=$(printf '\t')
while IFS="$tab" read -r step cwd run; do
  printf '%s' "$run" | sh "$SELF/format.sh" decode > "$w/run" || exit 2
  SHIPYARD_VERSION_STEP=$step SHIPYARD_VERSION_CWD=$cwd \
    awk -v check=history-version-use -v history_program_names=1 -f "$SELF/../host-tools.awk" "$w/run" || exit 2
done < "$w/steps"
