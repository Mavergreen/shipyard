#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/applicable.awk -- GitHub filter metacharacters have explicit whole-ref semantics; malformed ranges do not crash or prove applicability.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-globs.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
check() {
 pattern=$1;ref=$2;expected=$3
 printf "on:\n  push:\n    branches: ['%s']\njobs: {}\n" "$pattern" > "$w/input"
 sh "$S" read "$w/input" --out "$w/model"
 rc=0;sh "$S" applicable --model "$w/model" --event push --ref "refs/heads/$ref" > "$w/result" 2> "$w/error" || rc=$?
 case "$expected" in cannot-verify)[ "$rc" = 2 ];;*)[ "$rc" = 0 ];;esac || { cat "$w/error";exit 1; }
 awk -F '\t' -v want="$expected" '$1=="applicable" && $2==want {ok=1} $1=="end" {end=1} END {exit !(ok && end)}' "$w/result" || { echo "FAIL: glob $pattern on $ref";cat "$w/result";cat "$w/error";exit 1; }
 rm "$w/model"
}
check 'feature/*' feature/one yes
check 'feature/*' feature/a/b no
check 'feature/**' feature/a/b yes
check 'v[12].[0-9]+.[0-9]+' v1.12.3 yes
check 'v[12].[0-9]+.[0-9]+' v3.12.3 no
check '*.jsx?' page.js yes
check '*.jsx?' page.jsx yes
check '*.jsx?' page.jsxx no
check '**/README.md' README.md yes
check '**/README.md' deep/README.md yes
check 'docs/**/*.md' docs/README.md yes
check 'docs/**/*.md' docs/deep/page.md yes
check 'main' domain no
check '${{ vars.branch }}' main cannot-verify
check '[z-a]' main cannot-verify
printf 'PASS: policy-workflow-globs\n'
