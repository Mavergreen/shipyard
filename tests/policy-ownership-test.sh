#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/source-scope.sh -- only observed immutable vendored bytes may be excluded from authored-source rules.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-ownership.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"
mkdir -p "$w/repo/upstream tree/patches" "$w/repo/components/upstream"
printf 'upstream work queue\n' > "$w/repo/upstream tree/QUEUE.md"
printf 'upstream patch\n' > "$w/repo/upstream tree/patches/001.patch"
printf '\n## Conformance deviations\n- vendored:upstream tree: upstream: immutable upstream snapshot\n' >> "$w/repo/INGREDIENTS.md"
hash="$(sh "$here/scripts/policy/tree-digest.sh" "$w/repo/upstream tree")"
printf 'TREE_SHA256=%s\nTREE_FORMAT=shipyard-tree/v1\n' "$hash" > "$w/repo/components/upstream/version"
git -C "$w/repo" add .
[ "$(sh "$here/scripts/lib/vendored.sh" --list "$w/repo")" = 'upstream tree upstream' ] || { echo 'FAIL: shared vendor reader split a path containing spaces'; exit 1; }
filtered="$(printf 'upstream tree/QUEUE.md\noutside.txt\n' | sh "$here/scripts/lib/vendored.sh" "$w/repo")"
[ "$filtered" = outside.txt ] || { echo 'FAIL: shared vendor filter lost its exact namespace'; exit 1; }
S="$here/scripts/policy-check.sh"
run() { want=$1; rc=0; sh "$S" --root "$w/repo" --format records > "$w/report" 2> "$w/error" || rc=$?; [ "$rc" = "$want" ] || { echo "FAIL: ownership exit $rc, want $want: $(cat "$w/error")"; exit 1; }; sh "$here/scripts/policy/format.sh" validate "$w/report"; }
run 0
awk -F '\t' '
 $1=="result" {
  if($3!~/^(pass|not-applicable)$/)bad=1
  if($2=="working-files-private" && $3=="pass")private_proof++
  if($2=="local-compat-decision" && $3=="pass")decision_proof++
 }
 END {exit bad || private_proof!=1 || decision_proof!=1}' "$w/report"
printf 'local edit\n' >> "$w/repo/upstream tree/QUEUE.md"
run 2
printf 'upstream work queue\n' > "$w/repo/upstream tree/QUEUE.md"
printf 'hidden input\n' > "$w/repo/upstream tree/hidden"
printf 'upstream tree/hidden\n' >> "$w/repo/.gitignore"
run 2
rm "$w/repo/upstream tree/hidden"
printf 'authored work queue\n' > "$w/repo/QUEUE.md"; git -C "$w/repo" add QUEUE.md
run 1
printf 'PASS: policy-ownership\n'
