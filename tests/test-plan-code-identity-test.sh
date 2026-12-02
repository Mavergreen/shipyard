#!/bin/sh
# platform: host-agnostic
# spec: tests/test-evidence-test.sh -- test selection is bound to the trusted implementation as well as product inputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/test-plan-code.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
mkdir "$w/product/tests" "$w/trusted"
cp -R "$here/scripts/." "$w/trusted/"
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "measured fixture\\n"\n' > "$w/product/tests/behavior.sh"
printf 'actual fixture bytes\n' > "$w/product/input"
printf 'behavior\tfixture behavior is measured\tportable-files\tfixture:input\ttests/behavior.sh\t-\n' > "$w/product/test-plan.tsv"
git -C "$w/product" add .
sh "$here/scripts/policy/snapshot.sh" --root "$w/product" --out "$w/source"
plan() { sh "$w/trusted/test-plan.sh" --root "$w/product" --snapshot "$w/source" --tier checkout --host Linux/x86_64 --out "$w/$1.plan"; }
identity() { awk -F '\t' -v key="$2" '$1=="identity" && $2==key {print $3}' "$w/$1.plan"; }
plan before
for key in policy-code-sha256 helper-tree-sha256;do
 value=$(identity before "$key")
 [ "${#value}" = 64 ] || { echo "FAIL: test plan omitted $key";exit 1; }
 case "$value" in *[!a-f0-9]*)exit 1;;esac
done
printf '\n# changed trusted policy\n' >> "$w/trusted/policy/registry.tsv"
plan changed-policy
[ "$(identity before policy-code-sha256)" != "$(identity changed-policy policy-code-sha256)" ] || { echo 'FAIL: trusted policy change reused test selection identity';exit 1; }
[ "$(identity before helper-tree-sha256)" != "$(identity changed-policy helper-tree-sha256)" ] || exit 1
printf '\n# changed trusted executor\n' >> "$w/trusted/run-repo-tests.sh"
plan changed-executor
[ "$(identity changed-policy helper-tree-sha256)" != "$(identity changed-executor helper-tree-sha256)" ] || { echo 'FAIL: executor change reused helper identity';exit 1; }
[ "$(identity before source-snapshot-sha256)" = "$(identity changed-executor source-snapshot-sha256)" ] || { echo 'FAIL: helper binding depended on changing product source';exit 1; }
cp "$w/trusted/lib.sh" "$w/outside-helper"
rm "$w/trusted/lib.sh";ln -s "$w/outside-helper" "$w/trusted/lib.sh"
rc=0;plan linked-helper > "$w/linked-out" 2> "$w/linked-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/linked-helper.plan" ] || { echo 'FAIL: linked helper outside bound implementation was accepted';exit 1; }
printf 'PASS: test-plan-code-identity\n'
