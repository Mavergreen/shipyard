#!/bin/sh
# platform: host-agnostic -- needs python3 with PyYAML (CI-only), and bash, which runs a step's run: on GitHub
# spec: .github/workflows/scan-for-key.yml -- the scan step's own run: text, run against the real scanner:
#       a pull request from a fork has no key and records that it was not scanned, passing; a missing key
#       anywhere else fails; a clean run records its scan; a leak fails.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
python3 -c 'import yaml' 2>/dev/null || { echo "SKIP: needs a python3 with PyYAML"; exit 0; }
command -v bash >/dev/null || { echo "SKIP: needs bash"; exit 0; }
w="$(mktemp -d "${TMPDIR:-/tmp}/scan-wf-test.XXXXXX")"   # template: 10.9 BSD mktemp requires one
trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
python3 - "$here/../.github/workflows/scan-for-key.yml" "$w/step.sh" <<'EOF'
import sys, yaml
steps = yaml.safe_load(open(sys.argv[1]))["jobs"]["scan"]["steps"]
run = [s["run"] for s in steps if s.get("name", "").startswith("Scan the logs")]
assert len(run) == 1, "one scan step"
open(sys.argv[2], "w").write(run[0])
EOF
mkdir -p "$w/r/.shipyard/scripts" "$w/r/logs" "$w/r/dist"
cp "$here/../scripts/scan_for_key.py" "$w/r/.shipyard/scripts/"
printf 'a build log\n' > "$w/r/logs/build.txt"
head -c 96 /dev/urandom > "$w/key.bin"
KEY="$(base64 < "$w/key.bin" | tr -d '\n')"
step() {  # env assignments for the step; sets rc and out
  rc=0; out="$(cd "$w/r" && rm -f sparkle-key-scan.txt && env -i PATH="$PATH" GITHUB_RUN_ID=7 GITHUB_REPOSITORY=o/r "$@" bash -e "$w/step.sh" 2>&1)" || rc=$?
}
step SCAN_FORK_PR=yes SPARKLE_PRIVATE_KEY=
[ "$rc" -eq 0 ] && grep -q 'pull request from a fork' "$w/r/sparkle-key-scan.txt" \
  || fail "a fork PR with no key passes, recording that it was not scanned: rc=$rc $out"
step SCAN_FORK_PR=no SPARKLE_PRIVATE_KEY=
[ "$rc" -ne 0 ] && printf '%s\n' "$out" | grep -q 'could not scan' || fail "no key anywhere else fails: rc=$rc $out"
step SCAN_FORK_PR=no SPARKLE_PRIVATE_KEY="$KEY"
[ "$rc" -eq 0 ] && grep -q '^scanned 1 finished job log' "$w/r/sparkle-key-scan.txt" || fail "a clean run records its scan: rc=$rc $out"
printf 'leaked %s\n' "$KEY" > "$w/r/logs/leak.txt"
step SCAN_FORK_PR=yes SPARKLE_PRIVATE_KEY="$KEY"
[ "$rc" -ne 0 ] && printf '%s\n' "$out" | grep -q 'is in this run' || fail "a leak fails, fork or not: rc=$rc $out"
echo "ok: scan-for-key.yml's scan step passes a fork PR unscanned and nothing else"
