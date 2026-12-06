#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/committed-source.sh -- actual tracked bytes, link targets and executable kinds match the immutable original commit even when index flags hide changes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/committed-source.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source;mkdir "$r";git -C "$r" init -q
printf 'original\n' > "$r/file with %25 space";ln -s 'file with %25 space' "$r/link"
printf '.private/\n' > "$r/.gitignore"
printf 'binary\000bytes\377' > "$r/binary"
mkdir "$r/dir";printf 'nested\n' > "$r/dir/input"
git -C "$r" add .
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
revision=$(git -C "$r" rev-parse HEAD)
S=$here/scripts/policy/committed-source.sh
run() {
 name=$1;want=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.source"
 rc=0;sh "$S" --root "$r" --snapshot "$w/$name.source" --revision "$revision" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] && [ ! -s "$w/out" ] || { echo "FAIL: committed source $name returned $rc, want $want";cat "$w/out" "$w/error";exit 1; }
}
run original 0
# spec: scripts/policy/committed-source.sh -- one bounded Git blob stream serves the whole snapshot and must finish.
mkdir "$w/bin"
committed_git=$(command -v git)
committed_batch_calls=$w/batch-calls
export committed_git committed_batch_calls
cat > "$w/bin/git" <<'GIT'
#!/bin/sh
set -eu
case " $* " in
 *' cat-file --batch '*)
  printf '%s\n' batch >> "$committed_batch_calls"
  if [ "${committed_fixture:-complete}" = truncate ];then
   IFS= read -r object
   printf '%s blob 11\nshort' "$object"
   exit 0
  fi;;
esac
exec "$committed_git" "$@"
GIT
chmod +x "$w/bin/git"
(PATH="$w/bin:$PATH";export PATH;run batched-original 0)
[ "$?" -eq 0 ] || exit 1
[ -f "$w/batch-calls" ] && [ "$(awk 'END{print NR}' "$w/batch-calls")" = 1 ] || {
 echo 'FAIL: one complete tracked snapshot should use one batch reader'
 exit 1
}
(PATH="$w/bin:$PATH";committed_fixture=truncate;export PATH committed_fixture;run truncated-batch 2)
[ "$?" -eq 0 ] || exit 1
mv "$r/dir" "$w/real-dir";ln -s "$w/real-dir" "$r/dir"
rc=0;sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/linked-parent" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/linked-parent" ] || { echo 'FAIL: parent escaped source root';exit 1; }
rm "$r/dir";mv "$w/real-dir" "$r/dir"
printf 'binary\000changed\377' > "$r/binary";run changed-binary 1
printf 'binary\000bytes\377' > "$r/binary"
for flag in assume-unchanged skip-worktree;do
 git -C "$r" update-index "--$flag" 'file with %25 space'
 run "$flag-original" 0
 printf 'hidden change\n' > "$r/file with %25 space"
 [ -z "$(git -C "$r" status --porcelain)" ] || { echo 'FAIL: hidden-source control is not hidden';exit 1; }
 run "$flag-changed" 1
 printf 'original\n' > "$r/file with %25 space"
 git -C "$r" update-index "--no-$flag" 'file with %25 space'
done
chmod 755 "$r/file with %25 space";run changed-executable 1;chmod 644 "$r/file with %25 space"
rm "$r/link";ln -s missing "$r/link";run changed-link 1
rm "$r/link";ln -s 'file with %25 space' "$r/link"
rm "$r/link"
newline_target='file with %25 space
'
ln -s "$newline_target" "$r/link"
rc=0;sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/newline-target" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/newline-target" ] || { echo 'FAIL: unsupported newline target was normalized';exit 1; }
rm "$r/link";ln -s 'file with %25 space' "$r/link"
printf 'candidate\n' > "$r/new";run untracked-input 1;rm "$r/new"
mkdir "$r/.private";printf 'ignored\n' > "$r/.private/output";run ignored-private 0
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/stale.source"
printf 'changed\n' > "$r/file with %25 space"
rc=0;sh "$S" --root "$r" --snapshot "$w/stale.source" --revision "$revision" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: stale source snapshot was accepted';exit 1; }
printf 'original\n' > "$r/file with %25 space"
blob=$(git -C "$r" rev-parse "$revision:file with %25 space")
prefix=$(printf '%s' "$blob" | cut -c1-2);suffix=$(printf '%s' "$blob" | cut -c3-)
[ -f "$r/.git/objects/$prefix/$suffix" ] || { echo 'FAIL: missing-blob fixture requires loose object';exit 1; }
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/missing-blob.source"
rm "$r/.git/objects/$prefix/$suffix"
rc=0;sh "$S" --root "$r" --snapshot "$w/missing-blob.source" --revision "$revision" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo 'FAIL: missing original blob was accepted';exit 1; }
printf 'PASS: policy-committed-source\n'
