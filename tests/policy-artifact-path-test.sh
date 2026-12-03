#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-observation.sh -- static observation must exclude artifact-owned PATH tools before any credential-bearing metadata operation, even when the incomplete distribution is subsequently rejected.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-path.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w"
mkdir -p "$w/dist/tools"
sh "$here/scripts/release-plan.sh" --root "$w/product" --context "$w/context" --out "$w/plan"
for tool in dirname basename mktemp cp sh;do
 printf '#!/bin/sh\nprintf executed > "%s"\nexit 99\n' "$w/artifact-tool-ran" > "$w/dist/tools/$tool"
 chmod +x "$w/dist/tools/$tool"
done
mkdir "$w/prerequisite"
for observer in artifact compatibility;do
 set --
 [ "$observer" != compatibility ] || set -- --artifact-evidence "$w/prerequisite"
 rc=0
 PATH="$w/dist/tools:$PATH" GH_TOKEN=fixture-not-secret /bin/sh "$here/scripts/policy/$observer-observation.sh" produce --root "$w/product" --plan "$w/plan" --dist "$w/dist" --evidence "$w/evidence-$observer" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ ! -e "$w/artifact-tool-ran" ] || { echo "FAIL: $observer observer executed an artifact-owned metadata tool";exit 1; }
 [ "$rc" = 2 ] && [ ! -e "$w/evidence-$observer" ] || { echo "FAIL: $observer incomplete distribution returned $rc or began evidence";cat "$w/error";exit 1; }
done
printf 'PASS: policy-artifact-path\n'
