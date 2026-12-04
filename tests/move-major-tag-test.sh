#!/bin/sh
# platform: host-agnostic
# spec: scripts/move-major-tag.sh -- a publishing job can only advance its matching major tag from the current observed ancestor.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
git_bin=$(command -v git)
w=$(mktemp -d "${TMPDIR:-/tmp}/move-major-tag.XXXXXX");trap 'rm -rf "$w"' EXIT
tree="$w/tree";remote="$w/remote.git"
git init -q "$tree";git init -q --bare "$remote"
git -C "$tree" config user.name Fixture
git -C "$tree" config user.email fixture@example.invalid
for letter in a b c;do
 printf '%s\n' "$letter" > "$tree/source"
 git -C "$tree" add source;git -C "$tree" commit -qm "$letter"
 git -C "$tree" tag "$letter"
done
git -C "$tree" checkout -q --detach a
printf 'divergent\n' > "$tree/source"
git -C "$tree" add source;git -C "$tree" commit -qm divergent
git -C "$tree" tag divergent
git -C "$tree" checkout -q --detach b
git -C "$tree" remote add origin "$remote"
git -C "$remote" fetch -q --no-tags "$tree" \
 refs/tags/a:refs/tags/v1 refs/tags/b:refs/tags/v1.0.12 refs/tags/c:refs/tags/v1.0.13 \
 refs/tags/divergent:refs/test/divergent
fail() { printf 'FAIL: move-major-tag: %s\n' "$*" >&2;exit 1; }
remote_commit() { git -C "$remote" rev-parse 'refs/tags/v1^{commit}'; }
expect() { [ "$(remote_commit)" = "$(git -C "$tree" rev-parse "$1^{commit}")" ] || fail "moving tag should point to $1"; }
run() {
 expected=$1;release=$2
 status=0
 (cd "$tree" && sh "$here/scripts/move-major-tag.sh" "$release") > "$w/command" 2>&1 || status=$?
 [ "$status" = "$expected" ] || { cat "$w/command";fail "$release exit $status, expected $expected"; }
}
run 0 v1.0.12
expect b
[ "$(git -C "$remote" cat-file -t refs/tags/v1)" = tag ] || fail 'the moving ref should remain annotated'
run 2 v1.0.99
expect b

git -C "$remote" update-ref refs/tags/v1 refs/test/divergent
run 1 v1.0.12
expect divergent

git -C "$remote" update-ref refs/tags/v1 "$(git -C "$tree" rev-parse a)"
mkdir "$w/bin"
cat > "$w/bin/git" <<'STUB'
#!/bin/sh
# platform: host-agnostic
# spec: tests/move-major-tag-test.sh -- another release moves the ref just before the real local push.
for arg do
 if [ "$arg" = push ] && [ ! -e "$RACE_DONE" ];then
  : > "$RACE_DONE"
  "$GIT_BIN" -C "$RACE_BARE" update-ref refs/tags/v1 refs/tags/v1.0.13
 fi
done
exec "$GIT_BIN" "$@"
STUB
chmod +x "$w/bin/git"
RACE_BARE=$remote RACE_DONE=$w/race GIT_BIN=$git_bin PATH="$w/bin:$PATH" run 0 v1.0.12
[ -f "$w/race" ] || fail 'competing local write did not run'
expect c
git -C "$remote" update-ref refs/tags/v2.0.1 refs/tags/v1.0.12
run 0 v2.0.1
[ "$(git -C "$remote" rev-parse 'refs/tags/v2^{commit}')" = "$(git -C "$tree" rev-parse b)" ] ||
 fail 'the first release of a major must establish its moving tag'
[ -z "$(git -C "$tree" for-each-ref refs/shipyard/move-major)" ] ||
 fail 'temporary observed tag refs leaked into the checkout'
workflow=$here/.github/workflows/release.yml
check="$here/scripts/policy/workflow/major-tag.sh"
sh "$check" --workflow "$workflow" > "$w/workflow-report" || fail 'the actual workflow lacks the gated major-tag write'
sh "$here/scripts/policy/format.sh" validate "$w/workflow-report"
reject_workflow() {
 status=0
 sh "$check" --workflow "$1" > "$w/bad-workflow" 2>&1 || status=$?
 [ "$status" = 1 ] || fail "$2"
 sh "$here/scripts/policy/format.sh" validate "$w/bad-workflow"
 awk -F '\t' '$1=="result" && $2=="moving-tag-after-publish" && $3=="fail" {found=1} END{exit !found}' "$w/bad-workflow" ||
  fail 'the invalid dependency did not produce a policy verdict'
}
sed 's/needs: \[version-check, publish\]/needs: [version-check]/' "$workflow" > "$w/no-publish.yml"
reject_workflow "$w/no-publish.yml" 'the workflow passed without awaiting publish success'
sed '/^  major-tag:/,$s/if: needs.version-check.outputs.publishing/if: always() \&\& needs.version-check.outputs.publishing/' "$workflow" > "$w/always.yml"
reject_workflow "$w/always.yml" 'the workflow allowed moving the tag after publish failure'
printf 'PASS: move-major-tag\n'
