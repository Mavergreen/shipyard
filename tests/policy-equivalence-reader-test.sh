#!/bin/sh
# platform: host-agnostic
# spec: scripts/build-equivalence.sh -- a byte deviation cannot excuse an inability to read comparison inputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-reader.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/a" "$w/b" "$w/repo"
printf 'left\n' > "$w/a/value"
printf 'right\n' > "$w/b/value"
printf '# Ingredients\n\n## Conformance deviations\n\n- build-equivalence:value: genuine reviewed byte variation\n' > "$w/repo/INGREDIENTS.md"
chmod 000 "$w/a/value"
# Privileged hosts can still read mode 000. Inject the same cmp I/O status only
# for this real pair there; all metadata checks delegate to the actual cmp.
if [ -r "$w/a/value" ];then
 mkdir "$w/tools"
 command -v cmp > "$w/tools/real-cmp"
 printf '%s\n' "$w/a/value" > "$w/tools/input-a"
 printf '%s\n' "$w/b/value" > "$w/tools/input-b"
 cat > "$w/tools/cmp" <<'READER'
#!/bin/sh
case "$0" in */*)d=${0%/*};;*)exit 2;;esac
IFS= read -r a < "$d/input-a"
IFS= read -r b < "$d/input-b"
IFS= read -r program < "$d/real-cmp"
if [ "$#" = 3 ] && [ "$1" = -s ] && [ "$2" = "$a" ] && [ "$3" = "$b" ];then exit 2;fi
exec "$program" "$@"
READER
 chmod 755 "$w/tools/cmp"
 PATH=$w/tools:$PATH;export PATH
fi
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" "$w/a" "$w/b" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo "FAIL: unreadable comparison became excused success ($rc)";cat "$w/out" "$w/error";exit 1; }
printf 'PASS: policy-equivalence-reader\n'
