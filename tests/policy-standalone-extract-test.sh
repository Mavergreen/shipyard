#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-standalone-archive.sh -- expose only a fully validated static archive tree, without target execution, source changes, symlink-root substitution or partial output.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/standalone-extract.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/repo" "$w/input/widget-1.2/bin"
printf '#!/bin/sh\nprintf executed > "%s/target-ran"\n' "$w" > "$w/input/widget-1.2/bin/widget"
chmod 755 "$w/input/widget-1.2/bin/widget"
printf 'read-only data\n' > "$w/input/widget-1.2/data"
chmod 444 "$w/input/widget-1.2/data"
(cd "$w/input" && COPYFILE_DISABLE=1 tar czf "$w/widget-1.2-macos-x86_64.tar.gz" widget-1.2) || exit 1
mkdir "$w/tools"
command -v grep > "$w/tools/real-grep"
printf '%s\n' "$w/extracted" > "$w/tools/output"
cat > "$w/tools/grep" <<'OBSERVER'
#!/bin/sh
case "$0" in */*)d=${0%/*};;*)exit 2;;esac
IFS= read -r output < "$d/output"
IFS= read -r program < "$d/real-grep"
if [ -e "$output" ] || [ -L "$output" ];then : > "$d/exposed-during-validation";fi
exec "$program" "$@"
OBSERVER
chmod 755 "$w/tools/grep"
PATH=$w/tools:$PATH;export PATH
archive_sha=$(shasum -a 256 < "$w/widget-1.2-macos-x86_64.tar.gz" | cut -c1-64)
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/extracted" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] && [ -d "$w/extracted/bin" ] || { echo "FAIL: validated extraction returned $rc";cat "$w/error";exit 1; }
cmp -s "$w/input/widget-1.2/bin/widget" "$w/extracted/bin/widget" || { echo 'FAIL: extraction changed program bytes';exit 1; }
[ "$(ls -ld "$w/input/widget-1.2/bin/widget" | cut -c1-10)" = "$(ls -ld "$w/extracted/bin/widget" | cut -c1-10)" ] || { echo 'FAIL: extraction changed executable mode';exit 1; }
[ ! -e "$w/tools/exposed-during-validation" ] || { echo 'FAIL: extraction exposed its destination during validation';exit 1; }
[ "$(shasum -a 256 < "$w/widget-1.2-macos-x86_64.tar.gz" | cut -c1-64)" = "$archive_sha" ] || { echo 'FAIL: extraction changed source archive';exit 1; }
rm "$w/tools/grep"
[ "$(ls -ld "$w/extracted/data" | cut -c1-10)" = -r--r--r-- ] || { echo 'FAIL: extraction made read-only data writable';exit 1; }
[ ! -e "$w/target-ran" ] || { echo 'FAIL: static extraction executed target';exit 1; }
# spec: scripts/check-standalone-archive.sh -- Change the caller's archive after tar has listed it. Validation/extraction must consume one private snapshot, rather than expose content from a later archive.

mkdir -p "$w/freeze-dist" "$w/changed-source/widget-1.2"
cp "$w/widget-1.2-macos-x86_64.tar.gz" "$w/freeze-dist/widget-1.2-macos-x86_64.tar.gz"
printf 'contamination\n' > "$w/changed-source/widget-1.2/._bad"
(cd "$w/changed-source" && COPYFILE_DISABLE=1 tar czf "$w/replacement.tar.gz" widget-1.2) || exit 1
command -v tar > "$w/tools/real-tar"
printf '%s\n' "$w/freeze-dist/widget-1.2-macos-x86_64.tar.gz" > "$w/tools/original-archive"
printf '%s\n' "$w/replacement.tar.gz" > "$w/tools/replacement-archive"
cat > "$w/tools/tar" <<'CHANGER'
#!/bin/sh
case "$0" in */*)d=${0%/*};;*)exit 2;;esac
IFS= read -r program < "$d/real-tar"
IFS= read -r original < "$d/original-archive"
IFS= read -r replacement < "$d/replacement-archive"
rc=0
"$program" "$@" || rc=$?
if [ "$rc" = 0 ] && [ "${1-}" = -tzf ];then cp "$replacement" "$original";fi
exit "$rc"
CHANGER
chmod 755 "$w/tools/tar"
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/frozen" "$w/freeze-dist/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] && [ ! -e "$w/frozen/._bad" ] && [ -f "$w/frozen/bin/widget" ] || { echo "FAIL: extraction consumed different bytes after listing ($rc)";exit 1; }
rm "$w/tools/tar"
printf 'keep\n' > "$w/extracted/keep"
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/extracted" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ "$(cat "$w/extracted/keep")" = keep ] || { echo 'FAIL: extraction replaced existing output';exit 1; }
printf 'contamination\n' > "$w/input/widget-1.2/._bad"
(cd "$w/input" && COPYFILE_DISABLE=1 tar czf "$w/widget-1.2-macos-x86_64.tar.gz" widget-1.2) || exit 1
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/bad" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/bad" ] || { echo 'FAIL: contaminated archive published extracted output';exit 1; }
rm "$w/input/widget-1.2/._bad"
printf '#!/bin/sh\nprintf /usr/local/mavergreen/undeclared\n' > "$w/input/widget-1.2/bin/late"
chmod 755 "$w/input/widget-1.2/bin/late"
(cd "$w/input" && COPYFILE_DISABLE=1 tar czf "$w/widget-1.2-macos-x86_64.tar.gz" widget-1.2) || exit 1
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/late" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/late" ] || { echo 'FAIL: late validation finding exposed extracted tree';exit 1; }
rm "$w/input/widget-1.2/bin/late"
mkdir "$w/link-input"
ln -s "$w/input/widget-1.2" "$w/link-input/widget-1.2"
(cd "$w/link-input" && COPYFILE_DISABLE=1 tar czf "$w/widget-1.2-macos-x86_64.tar.gz" widget-1.2) || exit 1
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: default validation accepted symlink root ($rc)";exit 1; }
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/linked" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/linked" ] && [ ! -L "$w/linked" ] || { echo 'FAIL: symlink archive root published';exit 1; }
[ "$(ls -ld "$w/input/widget-1.2/data" | cut -c1-10)" = -r--r--r-- ] || { echo 'FAIL: validation changed original modes through symlink';exit 1; }
mkdir "$w/file-input"
printf 'not a directory\n' > "$w/file-input/widget-1.2"
(cd "$w/file-input" && COPYFILE_DISABLE=1 tar czf "$w/widget-1.2-macos-x86_64.tar.gz" widget-1.2) || exit 1
rc=0
sh "$here/scripts/check-standalone-archive.sh" --repo "$w/repo" "$w/widget-1.2-macos-x86_64.tar.gz" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: default validation accepted a file as the top directory ($rc)";exit 1; }
printf 'PASS: policy-standalone-extract\n'
