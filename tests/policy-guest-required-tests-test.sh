#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh -- a release acceptance job must fail when an explicitly required guest test skips.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/guest-required-tests.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/tests"
cat > "$w/tests/pass.sh" <<'PASS'
#!/bin/sh
# platform: host-agnostic
printf 'guest-pass\n'
PASS
cat > "$w/tests/skip.sh" <<'SKIP'
#!/bin/sh
# platform: host-agnostic
printf 'guest-skip\n'
exit 77
SKIP
cat > "$w/tests/fail.sh" <<'FAIL'
#!/bin/sh
# platform: host-agnostic
printf 'guest-fail\n'
exit 3
FAIL
cp "$w/tests/pass.sh" "$w/tests/persistent-pass.sh"
mv "$w/tests/fail.sh" "$w/fail.saved"
run() {
 name=$1;expected=$2;shift 2
 rc=0
 (cd "$w" && MAVERICKS_TEST_JOBS=1 sh "$here/scripts/run-repo-tests.sh" "$@") > "$w/$name.log" 2>&1 || rc=$?
 [ "$rc" = "$expected" ] || { cat "$w/$name.log";printf 'FAIL: %s returned %s, expected %s\n' "$name" "$rc" "$expected";exit 1; }
}
run ordinary 0
grep -Fq 'SKIP tests/skip.sh' "$w/ordinary.log"
mv "$w/fail.saved" "$w/tests/fail.sh"
run pass 0 --required-guest tests/pass.sh tests/persistent-pass.sh
grep -Fq 'PASS tests/persistent-pass.sh' "$w/pass.log"
run skipped 1 --required-guest tests/skip.sh tests/pass.sh
grep -Fq 'FAIL tests/skip.sh (exit 77)' "$w/skipped.log"
grep -Fq 'guest-skip' "$w/skipped.log"
grep -Fq 'PASS tests/pass.sh' "$w/skipped.log"
run failed 1 --required-guest tests/fail.sh
grep -Fq 'FAIL tests/fail.sh (exit 3)' "$w/failed.log"
run missing 2 --required-guest tests/pass.sh tests/missing.sh
if grep -Fq 'PASS tests/pass.sh' "$w/missing.log";then exit 1;fi
run empty 2 --required-guest
run traversal 2 --required-guest tests/../tests/pass.sh
ln -s pass.sh "$w/tests/alias.sh"
run symlink 2 --required-guest tests/alias.sh
printf 'PASS: policy-guest-required-tests\n'
