#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh and scripts/test-evidence.sh -- runtime observations are valid only for the actual OS/kernel/process/hardware context measured during execution.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/evidence-host.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
r=$w/product
mkdir -p "$r/tests" "$w/tools" "$w/dist"
printf '#!/bin/sh\n# platform: host-agnostic\nprintf observed\\\\n\n' > "$r/tests/observe.sh"
printf 'observe\tactual runtime context\tportable-files\tfixture:INGREDIENTS.md\ttests/observe.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
real_uname=$(command -v uname)
# spec: scripts/test-evidence.sh -- The trusted host probe is controlled outside the candidate tree. All other uname operations use the real host; only a kernel update is simulated.

printf '%s\n' "$real_uname" > "$w/tools/uname-path"
printf 'context-before\n' > "$w/tools/kernel"
cat > "$w/tools/uname" <<'PROBE'
#!/bin/sh
case "$0" in */*)d=${0%/*};;*)exit 2;;esac
if [ "$#" = 1 ] && [ "$1" = -r ];then cat "$d/kernel";exit;fi
IFS= read -r program < "$d/uname-path"
exec "$program" "$@"
PROBE
chmod 755 "$w/tools/uname"
PATH=$w/tools:$PATH
export PATH
host=$(uname -s)/$(uname -m)
case "$host" in Linux/aarch64)host=Linux/arm64;;esac
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier runtime --host "$host" --out "$w/plan"
(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --evidence "$w/evidence") || exit 1
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" --dist "$w/dist" --out "$w/current"
printf 'context-after\n' > "$w/tools/kernel"
rc=0
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" --dist "$w/dist" --out "$w/stale" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale" ] || { echo "FAIL: changed runtime kernel accepted old evidence ($rc)";exit 1; }
rc=0
(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --evidence "$w/stale-run") > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale-run" ] || { echo "FAIL: stale runtime plan executed ($rc)";exit 1; }
printf 'context-before\n' > "$w/tools/kernel"
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" --dist "$w/dist" --out "$w/restored"
awk -F '\t' '$1=="identity" && $2=="runtime-kernel" && $3=="context-before" {ok=1} END {exit !ok}' "$w/restored" || { echo 'FAIL: verified report omits measured kernel';exit 1; }
# spec: scripts/test-evidence.sh -- Simulate a host update while the verifier classifies an actual observation log. The wrapper delegates all parsing to the real awk and changes only host context.

real_awk=$(command -v awk)
printf '%s\n' "$real_awk" > "$w/tools/awk-path"
cat > "$w/tools/awk" <<'CLASSIFIER'
#!/bin/sh
case "$0" in */*)d=${0%/*};;*)exit 2;;esac
IFS= read -r program < "$d/awk-path"
rc=0
"$program" "$@" || rc=$?
if [ "${1-}" = -v ] && [ "${2-}" = t=tests/observe.sh ] && [ -f "$d/update-during-verification" ];then
 printf 'context-after\n' > "$d/kernel"
 rm "$d/update-during-verification"
fi
exit "$rc"
CLASSIFIER
chmod 755 "$w/tools/awk"
: > "$w/tools/update-during-verification"
rc=0
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" --dist "$w/dist" --out "$w/updated-during-verification" > "$w/out" 2> "$w/error" || rc=$?
[ "$(cat "$w/tools/kernel")" = context-after ] || { echo 'FAIL: verifier host update was not exercised';exit 1; }
[ "$rc" = 2 ] && [ ! -e "$w/updated-during-verification" ] || { echo "FAIL: host update during verification published report ($rc)";exit 1; }
printf 'context-before\n' > "$w/tools/kernel"
# spec: scripts/test-evidence.sh -- A host change while an actual selected subject runs must prevent a final receipt.
cat > "$r/tests/observe.sh" <<'SUBJECT'
#!/bin/sh
# platform: host-agnostic
printf 'context-after\n' > "$1"
SUBJECT
printf '%s' "$w/tools/kernel" | sh "$here/scripts/policy/format.sh" encode > "$r/arguments.tsv"
printf '\n' >> "$r/arguments.tsv"
printf 'observe\tactual runtime context\tportable-files\tfixture:INGREDIENTS.md\ttests/observe.sh\targuments.tsv\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/during.source"
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/during.source" --tier runtime --host "$host" --out "$w/during.plan"
rc=0
(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/during.plan" --evidence "$w/during.evidence") > "$w/out" 2> "$w/error" || rc=$?
[ "$(cat "$w/tools/kernel")" = context-after ] || { echo 'FAIL: context-changing subject did not execute';exit 1; }
[ "$rc" = 2 ] && [ ! -e "$w/during.evidence/results.tsv" ] || { echo "FAIL: changing runtime host published final receipt ($rc)";exit 1; }
printf 'PASS: test-evidence-host\n'
