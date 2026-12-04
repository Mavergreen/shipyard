#!/bin/sh
# platform: host-agnostic
# spec: scripts/publish-check-readme.sh -- incomplete release history cannot exempt the target README.
set -eu
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/publish-first-readme.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/bin"
git init -q "$w/repo"
commit() {
 git -C "$w/repo" add -A
 git -C "$w/repo" -c core.hooksPath=/dev/null -c commit.gpgsign=false \
  -c user.name=Fixture -c user.email=fixture@example.invalid commit --allow-empty -qm fixture
}
commit
target=HEAD
cat > "$w/bin/gh" <<'GH'
#!/bin/sh
[ "$1" = api ] && [ "$2" = 'repos/Mavergreen/widget/releases?per_page=1' ] && [ "$3" = --jq ] || exit 8
printf '%s\n' "$FIXTURE_RELEASE_COUNT"
exit "$FIXTURE_RELEASE_STATUS"
GH
chmod 755 "$w/bin/gh"
run() {
 expected=$1;count=$2;status=$3;rc=0
 FIXTURE_RELEASE_COUNT=$count FIXTURE_RELEASE_STATUS=$status PATH="$w/bin:$PATH" \
  sh "$root/scripts/publish-check-readme.sh" Mavergreen/widget "$w/repo" "$target" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { printf 'FAIL: release count %s, read status %s, got %s, want %s\n' "$count" "$status" "$rc" "$expected"; cat "$w/error"; exit 1; }
}
run 2 1 8
run 2 '' 0
run 2 unexpected 0
run 2 2 0
run 1 0 0
run 0 1 0
printf 'This README has not been read or edited by a human.\n' > "$w/repo/README.md"
commit
printf 'Uncommitted marker removal.\n' > "$w/repo/README.md"
run 1 0 0
printf 'Reviewed project description.\n' > "$w/repo/README.md"
commit
run 0 0 0
target=HEAD~1
run 2 0 0
target=HEAD
mv "$w/repo/README.md" "$w/repo/link-target"
ln -s link-target "$w/repo/README.md"
commit
run 1 0 0
printf 'PASS: publish-first-readme\n'
