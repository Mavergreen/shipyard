#!/bin/sh
# platform: host-agnostic
# spec: tests/release-plan-test.sh -- the installed/Fleet entry point shares the pure planner and returns no partial records on failure.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/release-plan-remote.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
printf '# Ingredients\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' > "$w/product/INGREDIENTS.md"
printf '1.2\n' > "$w/product/UPSTREAM_VERSION"
git -C "$w/product" add .
git -C "$w/product" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture
cat > "$w/context" <<'CONTEXT'
schema	shipyard-release-context/v1
identity	product	widget
identity	repository	Mavergreen/widget
identity	model	deliberate
identity	event	workflow_dispatch
identity	ref	refs/heads/main
identity	local-release	true
identity	reconcile	false
identity	package	false
identity	modern-smoke	false
identity	releases-complete	false
end	10
CONTEXT
rc=0;sh "$here/scripts/policy/remote.sh" release-plan --root "$w/product" < "$w/context" > "$w/remote" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: release-plan facade returned $rc";cat "$w/error";exit 1; }
sh "$here/scripts/release-plan.sh" --root "$w/product" --context "$w/context" --out "$w/direct"
cmp -s "$w/remote" "$w/direct" || { echo 'FAIL: remote entry point differs from direct planner';exit 1; }
sh "$here/scripts/policy/release-plan-format.sh" "$w/remote"
rc=0;printf 'incomplete\n' | sh "$here/scripts/policy/remote.sh" release-plan --root "$w/product" > "$w/bad" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/bad" ] || { echo 'FAIL: invalid context emitted a partial plan';exit 1; }
printf 'PASS: policy-release-plan-remote\n'
