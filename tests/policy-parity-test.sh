#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- one semantic corpus for Linux, 10.9 and modern macOS.
set -eu
root="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$root/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-parity.XXXXXX")"; trap 'rm -rf "$w"' EXIT
r="$w/repo"; policy_fixture "$r"
fail() { printf 'FAIL: policy-parity: %s\n' "$*" >&2; exit 1; }
run_case() {
 name=$1; want=$2
 rc=0; sh "$root/scripts/policy-check.sh" --root "$r" --format records > "$w/$name" || rc=$?
 [ "$rc" = "$want" ] || fail "$name exit $rc, want $want"
 sh "$root/scripts/policy/format.sh" validate "$w/$name" || fail "$name incomplete"
 awk -F '\t' -v c="$name" '$1=="result" {print c "\t" $2 "\t" $3}' "$w/$name" | LC_ALL=C sort >> "$w/observed"
}
: > "$w/observed"
run_case clean 0
printf '1.0\n' > "$r/VERSION"; git -C "$r" add -f VERSION
run_case tracked-version 1
git -C "$r" rm -q --cached VERSION; rm "$r/VERSION"
mkdir -p "$r/.superpowers"; printf 'private\n' > "$r/.superpowers/QUEUE.md"; git -C "$r" add -f .superpowers/QUEUE.md
run_case tracked-work 1
cat > "$w/expected" <<'DATA'
clean	artifact-gate-wired	not-applicable
clean	assertions-fail	not-applicable
clean	automerge-exception	not-applicable
clean	automerge-preset-no-repeat	not-applicable
clean	automerge-policy	not-applicable
clean	build-output-ignored	not-applicable
clean	build-outside-source	not-applicable
clean	cannot-verify-blocked	pass
clean	cmake-https-offline	not-applicable
clean	compiler-deviation	not-applicable
clean	consumer-no-prefix-override	not-applicable
clean	consumer-preset-inheritance	not-applicable
clean	conventions-wired	not-applicable
clean	deviation-reason	not-applicable
clean	history-complete	not-applicable
clean	ingredients-present	pass
clean	key-bridge	not-applicable
clean	launcher-only	not-applicable
clean	local-compat-decision	pass
clean	msc-template	not-applicable
clean	no-cmake-user-registry	not-applicable
clean	no-queue-citations	pass
clean	no-tag-trigger	not-applicable
clean	no-vendored-shipyard	not-applicable
clean	packager-shared	not-applicable
clean	plugin-refresh	not-applicable
clean	preset-root-derived	not-applicable
clean	root-derived	not-applicable
clean	host-guard-explicit	not-applicable
clean	fetch-pinned	not-applicable
clean	trust-declared	not-applicable
clean	workflow-mentions-comment-boundary	not-applicable
clean	self-policy-tested	not-applicable
clean	legacy-gate-coverage	not-applicable
clean	line-discovery-by-consumer	not-applicable
clean	queue-local	not-applicable
clean	shared-helper-only	not-applicable
clean	derived-upstream	not-applicable
clean	registry-line-identity	not-applicable
clean	registry-member	not-applicable
clean	registry-name-safe	not-applicable
clean	legacy-grandfather-burndown	not-applicable
clean	registry-no-new-cross	not-applicable
clean	registry-unique	not-applicable
clean	release-concurrency	not-applicable
clean	renovate-manager-current	not-applicable
clean	renovate-path	not-applicable
clean	renovate-shared-preset	not-applicable
clean	retired-lines-dir	pass
clean	rule-explanation-fixtures	not-applicable
clean	scaffold-drift	not-applicable
clean	shell-helper-names	not-applicable
clean	subshell-status-read	not-applicable
clean	target-gap-scoped	not-applicable
clean	target-required	not-applicable
clean	tests-discovered	not-applicable
clean	transition-exit-task	not-applicable
clean	transition-plan-current	not-applicable
clean	line-bootstrap-cap	not-applicable
clean	upstream-pin	not-applicable
clean	user-presets-private	not-applicable
clean	vendored-tree-declaration	not-applicable
clean	vendored-tree-immutable	not-applicable
clean	vendored-tree-scan-exclusion	not-applicable
clean	version-output-ignored	pass
clean	version-untracked	pass
clean	version-wrapper	not-applicable
clean	test-version-not-literal	not-applicable
clean	version-wrapper-tracked	not-applicable
clean	workflow-duplicate-keys	not-applicable
clean	working-files-private	pass
clean	wrapper-closure	not-applicable
tracked-version	artifact-gate-wired	not-applicable
tracked-version	assertions-fail	not-applicable
tracked-version	automerge-exception	not-applicable
tracked-version	automerge-preset-no-repeat	not-applicable
tracked-version	automerge-policy	not-applicable
tracked-version	build-output-ignored	not-applicable
tracked-version	build-outside-source	not-applicable
tracked-version	cannot-verify-blocked	pass
tracked-version	cmake-https-offline	not-applicable
tracked-version	compiler-deviation	not-applicable
tracked-version	consumer-no-prefix-override	not-applicable
tracked-version	consumer-preset-inheritance	not-applicable
tracked-version	conventions-wired	not-applicable
tracked-version	deviation-reason	not-applicable
tracked-version	history-complete	not-applicable
tracked-version	ingredients-present	pass
tracked-version	key-bridge	not-applicable
tracked-version	launcher-only	not-applicable
tracked-version	local-compat-decision	pass
tracked-version	msc-template	not-applicable
tracked-version	no-cmake-user-registry	not-applicable
tracked-version	no-queue-citations	pass
tracked-version	no-tag-trigger	not-applicable
tracked-version	no-vendored-shipyard	not-applicable
tracked-version	packager-shared	not-applicable
tracked-version	plugin-refresh	not-applicable
tracked-version	preset-root-derived	not-applicable
tracked-version	root-derived	not-applicable
tracked-version	host-guard-explicit	not-applicable
tracked-version	fetch-pinned	not-applicable
tracked-version	trust-declared	not-applicable
tracked-version	workflow-mentions-comment-boundary	not-applicable
tracked-version	self-policy-tested	not-applicable
tracked-version	legacy-gate-coverage	not-applicable
tracked-version	line-discovery-by-consumer	not-applicable
tracked-version	queue-local	not-applicable
tracked-version	shared-helper-only	not-applicable
tracked-version	derived-upstream	not-applicable
tracked-version	registry-line-identity	not-applicable
tracked-version	registry-member	not-applicable
tracked-version	registry-name-safe	not-applicable
tracked-version	legacy-grandfather-burndown	not-applicable
tracked-version	registry-no-new-cross	not-applicable
tracked-version	registry-unique	not-applicable
tracked-version	release-concurrency	not-applicable
tracked-version	renovate-manager-current	not-applicable
tracked-version	renovate-path	not-applicable
tracked-version	renovate-shared-preset	not-applicable
tracked-version	retired-lines-dir	pass
tracked-version	rule-explanation-fixtures	not-applicable
tracked-version	scaffold-drift	not-applicable
tracked-version	shell-helper-names	not-applicable
tracked-version	subshell-status-read	not-applicable
tracked-version	target-gap-scoped	not-applicable
tracked-version	target-required	not-applicable
tracked-version	tests-discovered	not-applicable
tracked-version	transition-exit-task	not-applicable
tracked-version	transition-plan-current	not-applicable
tracked-version	line-bootstrap-cap	not-applicable
tracked-version	upstream-pin	not-applicable
tracked-version	user-presets-private	not-applicable
tracked-version	vendored-tree-declaration	not-applicable
tracked-version	vendored-tree-immutable	not-applicable
tracked-version	vendored-tree-scan-exclusion	not-applicable
tracked-version	version-output-ignored	pass
tracked-version	version-untracked	fail
tracked-version	version-wrapper	not-applicable
tracked-version	test-version-not-literal	not-applicable
tracked-version	version-wrapper-tracked	not-applicable
tracked-version	workflow-duplicate-keys	not-applicable
tracked-version	working-files-private	pass
tracked-version	wrapper-closure	not-applicable
tracked-work	artifact-gate-wired	not-applicable
tracked-work	assertions-fail	not-applicable
tracked-work	automerge-exception	not-applicable
tracked-work	automerge-preset-no-repeat	not-applicable
tracked-work	automerge-policy	not-applicable
tracked-work	build-output-ignored	not-applicable
tracked-work	build-outside-source	not-applicable
tracked-work	cannot-verify-blocked	pass
tracked-work	cmake-https-offline	not-applicable
tracked-work	compiler-deviation	not-applicable
tracked-work	consumer-no-prefix-override	not-applicable
tracked-work	consumer-preset-inheritance	not-applicable
tracked-work	conventions-wired	not-applicable
tracked-work	deviation-reason	not-applicable
tracked-work	history-complete	not-applicable
tracked-work	ingredients-present	pass
tracked-work	key-bridge	not-applicable
tracked-work	launcher-only	not-applicable
tracked-work	local-compat-decision	pass
tracked-work	msc-template	not-applicable
tracked-work	no-cmake-user-registry	not-applicable
tracked-work	no-queue-citations	pass
tracked-work	no-tag-trigger	not-applicable
tracked-work	no-vendored-shipyard	not-applicable
tracked-work	packager-shared	not-applicable
tracked-work	plugin-refresh	not-applicable
tracked-work	preset-root-derived	not-applicable
tracked-work	root-derived	not-applicable
tracked-work	host-guard-explicit	not-applicable
tracked-work	fetch-pinned	not-applicable
tracked-work	trust-declared	not-applicable
tracked-work	workflow-mentions-comment-boundary	not-applicable
tracked-work	self-policy-tested	not-applicable
tracked-work	legacy-gate-coverage	not-applicable
tracked-work	line-discovery-by-consumer	not-applicable
tracked-work	queue-local	not-applicable
tracked-work	shared-helper-only	not-applicable
tracked-work	derived-upstream	not-applicable
tracked-work	registry-line-identity	not-applicable
tracked-work	registry-member	not-applicable
tracked-work	registry-name-safe	not-applicable
tracked-work	legacy-grandfather-burndown	not-applicable
tracked-work	registry-no-new-cross	not-applicable
tracked-work	registry-unique	not-applicable
tracked-work	release-concurrency	not-applicable
tracked-work	renovate-manager-current	not-applicable
tracked-work	renovate-path	not-applicable
tracked-work	renovate-shared-preset	not-applicable
tracked-work	retired-lines-dir	pass
tracked-work	rule-explanation-fixtures	not-applicable
tracked-work	scaffold-drift	not-applicable
tracked-work	shell-helper-names	not-applicable
tracked-work	subshell-status-read	not-applicable
tracked-work	target-gap-scoped	not-applicable
tracked-work	target-required	not-applicable
tracked-work	tests-discovered	not-applicable
tracked-work	transition-exit-task	not-applicable
tracked-work	transition-plan-current	not-applicable
tracked-work	line-bootstrap-cap	not-applicable
tracked-work	upstream-pin	not-applicable
tracked-work	user-presets-private	not-applicable
tracked-work	vendored-tree-declaration	not-applicable
tracked-work	vendored-tree-immutable	not-applicable
tracked-work	vendored-tree-scan-exclusion	not-applicable
tracked-work	version-output-ignored	pass
tracked-work	version-untracked	pass
tracked-work	version-wrapper	not-applicable
tracked-work	test-version-not-literal	not-applicable
tracked-work	version-wrapper-tracked	not-applicable
tracked-work	workflow-duplicate-keys	not-applicable
tracked-work	working-files-private	fail
tracked-work	wrapper-closure	not-applicable
DATA
# spec: scripts/policy/evaluate.sh -- compare every case and verdict without depending on fixture row insertion order.
LC_ALL=C sort "$w/expected" > "$w/expected-ordered"
LC_ALL=C sort "$w/observed" > "$w/observed-ordered"
diff -u "$w/expected-ordered" "$w/observed-ordered" || fail 'host changed semantic verdicts'
printf 'PASS: policy-parity (three complete semantic cases)\n'
