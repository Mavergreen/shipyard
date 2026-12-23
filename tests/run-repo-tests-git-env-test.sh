#!/bin/sh
# platform: host-agnostic
#   usage: run-repo-tests-git-env-test.sh
#          run-repo-tests.sh hands no test a git variable that points git elsewhere: with GIT_DIR,
#          GIT_WORK_TREE and GIT_INDEX_FILE exported at a caller's checkout, a test that commits in its
#          own temporary repo leaves the caller's HEAD, index and files as they were (QUEUE 363).
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/run-repo-tests.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/run-repo-tests-git-env-test.XXXXXX")"; trap 'rm -rf "$work"' EXIT
fail() { echo "FAIL: run-repo-tests git env: $*"; exit 1; }
c="$work/caller"; mkdir -p "$c"
git -C "$c" init -q
git -C "$c" config user.email t@example.com
git -C "$c" config user.name t
echo a > "$c/f"; git -C "$c" add f; git -C "$c" commit -qm caller-base
echo staged > "$c/g"; git -C "$c" add g; echo unstaged > "$c/f"
head="$(git -C "$c" rev-parse HEAD)"; index="$(git -C "$c" ls-files -s | cksum)"
mkdir -p "$work/suite/tests"
cat > "$work/suite/tests/a-commits.sh" <<'SH'
#!/bin/sh
# platform: host-agnostic
set -eu
if env | grep -E '^GIT_(DIR|WORK_TREE|INDEX_FILE)='; then exit 1; fi
r="$(mktemp -d "${TMPDIR:-/tmp}/a-commits.XXXXXX")"
git -C "$r" init -q
git -C "$r" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m from-a-test
rm -rf "$r"
SH
out="$(cd "$work/suite" && GIT_DIR="$c/.git" GIT_WORK_TREE="$c" GIT_INDEX_FILE="$c/.git/index" sh "$S" 2>&1)" \
  || fail "the suite failed: $out"
printf '%s\n' "$out" | grep -q 'PASS tests/a-commits.sh' || fail "the test did not pass: $out"
[ "$(git -C "$c" rev-parse HEAD)" = "$head" ] || fail "the caller's HEAD moved: $(git -C "$c" log --oneline -3)"
[ "$(git -C "$c" ls-files -s | cksum)" = "$index" ] || fail "the caller's index changed"
[ "$(cat "$c/f")" = unstaged ] || fail "the caller's unstaged edit is gone"
echo "PASS: run-repo-tests hands no test a git variable that points at the caller's checkout"
