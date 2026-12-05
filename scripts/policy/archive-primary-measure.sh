#!/bin/sh
# platform: host-agnostic
# spec: tests/stage-pkg-from-archive-test.sh -- compare the shared derivation's surviving paths with the package's actual installed bytes and link targets.
set -eu
usage() { printf 'usage: archive-primary-measure.sh REPO ARCHIVE (PACKAGE | --volume INSTALLED_VOLUME)\n' >&2;exit 2; }
case "$#:${3:-}" in
  3:--volume)usage;;
  4:--volume|3:*) ;;
  *)usage;;
esac
POLICY=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
SELF=$POLICY/..
. "$SELF/lib/standalone-tree.sh"
. "$SELF/lib/requires.sh"
repo=$1
archive=$2
package=$3
volume=
say() { printf 'archive-primary: %s\n' "$1" >&2;exit "$2"; }
bundle_refuse() { printf 'bundled-requires fail\n';say "$1" 1; }
[ -f "$archive" ] && [ ! -L "$archive" ] || say 'the archive must be a regular file' 2
if [ "$#" = 4 ]; then
  volume=$4
  [ -d "$volume" ] && [ ! -L "$volume" ] || say 'the measured package volume must be a regular directory' 2
  package='installed volume'
else
  [ -f "$package" ] && [ ! -L "$package" ] || say 'the paired package must be a regular file' 2
fi
identity=$(shipyard_standalone_top "${archive##*/}") || say 'the archive has no canonical product and version' 2
top=${identity% *}
product=${identity##* }
version=${top#"$product-"}
product_tree=$(shipyard_standalone_pkg_path "$product" '')
list=packaging/$product.standalone-bundled
w=$(mktemp -d "${TMPDIR:-/tmp}/archive-primary-measure.XXXXXX")
trap 'chmod -R u+w "$w" 2>/dev/null || :; rm -rf "$w"' EXIT
GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
read_git() { sh "$POLICY/git-read.sh" "$repo" "$@"; }
head=$(read_git rev-parse --verify 'HEAD^{commit}') || say 'the tracked source commit is unavailable' 2
read_git ls-tree "$head" -- "$list" > "$w/list-entry" || say 'the committed bundled list is unavailable' 2
LC_ALL=C awk -F '\t' -v path="$list" 'NF==2 && $2==path && $1~/^100(644|755) blob / {n++} END{exit !(NR==1 && n==1)}' \
  "$w/list-entry" || say "$list is not a committed regular file" 2
read_git show "$head:$list" > "$w/bundled" || say 'the committed bundled list cannot be read' 2
shipyard_standalone_real_parents "$repo" "$list" && [ -f "$repo/$list" ] && [ ! -L "$repo/$list" ] &&
  cmp -s "$repo/$list" "$w/bundled" ||
  say "$list differs from the selected commit" 2
if [ -z "$volume" ]; then
  volume=$w/volume
  sh "$SELF/pkg_read.sh" volume "$package" "$volume" || say 'cannot prepare the package installed volume' 2
fi
manifest=$volume/$product_tree/mavergreen.plist
shipyard_standalone_real_parents "$volume" "$product_tree/mavergreen.plist" && [ -f "$manifest" ] && [ ! -L "$manifest" ] ||
  say 'the paired package does not provide a physical product manifest' 2
reader=$(sh "$SELF/fetch_stevedore.sh") || say 'cannot prepare the package manifest reader' 2
requires=$(mavergreen_archive_requirements "$reader" "$manifest" "$w/requires-error" "$product" "$version") ||
  say "$(cat "$w/requires-error")" 2
set -- --repo "$repo"
requirement_shorts=' '
while IFS= read -r requirement;do
  [ -n "$requirement" ] || continue
  requirement_shorts="$requirement_shorts$requirement "
  set -- "$@" --requires "$requirement"
done <<REQUIRES
$requires
REQUIRES
bundle_status=0
bundle_error=$(shipyard_standalone_declared_bundles "$w/bundled" "$requirement_shorts" 2>&1) || bundle_status=$?
case "$bundle_status" in
  0);;
  1) bundle_refuse "$bundle_error";;
  *) say "$bundle_error" 2;;
esac
status=0
sh "$SELF/stage_pkg_from_archive.sh" "$@" "$archive" "$w/bundled" "$w/derived" > "$w/derive.log" 2>&1 || status=$?
case "$status" in
  0);;
  1) cat "$w/derive.log" >&2;say 'the shared derivation refused the paired archive' 1;;
  *) cat "$w/derive.log" >&2;say 'the shared derivation could not measure the paired archive' 2;;
esac
while read -r requirement path || [ -n "$requirement" ];do
  [ -n "$requirement" ] || continue
  removed=$product_tree/$path
  shipyard_standalone_real_parents "$volume" "$removed" || bundle_refuse "$removed has a redirected installed parent"
  if [ -e "$volume/$removed" ] || [ -L "$volume/$removed" ]; then
    shipyard_standalone_required_sibling_link "$path" "$requirement" "$volume/$removed" ||
      bundle_refuse "$removed still carries the bundled requirement $requirement"
  fi
  while [ "$removed" != "$product_tree" ];do
    removed=${removed%/*}
    [ "$removed" != "$product_tree" ] || break
    [ ! -d "$w/derived/$removed" ] || break
    [ -d "$volume/$removed" ] || continue
    entries=$(find "$volume/$removed" -mindepth 1 -maxdepth 1 -print) ||
      say "$removed cannot be enumerated" 2
    [ -n "$entries" ] || bundle_refuse "$removed is an empty parent of bundled requirement $requirement"
  done
done < "$w/bundled"
printf 'bundled-requires pass\n'
# spec: tests/stage-pkg-from-archive-test.sh -- reproduce the component writer's normalization on the disposable expected tree before checking installed modes.
sh "$SELF/policy/normalize-payload-modes.sh" "$w/derived" > "$w/normalize.log" 2>&1 ||
  say "cannot normalize the derived payload: $(tail -1 "$w/normalize.log")" 2
find "$w/derived" -mindepth 1 -print > "$w/paths" || say 'cannot enumerate the staged derivation' 2
file_mode() (
  detail=$(LC_ALL=C ls -ld "$1") || exit 2
  printf '%.10s' "$detail"
)
count=0
while IFS= read -r source;do
  path=${source#"$w/derived/"}
  installed=$volume/$path
  shipyard_standalone_real_parents "$volume" "$path" || say "$path has a redirected installed parent" 1
  if [ -L "$source" ];then
    [ -L "$installed" ] || say "$path is missing its derived symbolic link" 1
    expected=$(readlink "$source") && actual=$(readlink "$installed") || say "$path has an unreadable link target" 2
    [ "$actual" = "$expected" ] || say "$path differs from the derived link target" 1
  elif [ -f "$source" ];then
    [ -f "$installed" ] && [ ! -L "$installed" ] || say "$path is missing its derived regular file" 1
    status=0;cmp -s "$source" "$installed" || status=$?
    case "$status" in
      0);;1)say "$path differs from the derived file bytes" 1;;*)say "$path could not be compared" 2;;
    esac
    expected_mode=$(file_mode "$source") && installed_mode=$(file_mode "$installed") || say "$path has an unreadable mode" 2
    [ "$installed_mode" = "$expected_mode" ] || say "$path differs from the derived file mode" 1
  elif [ -d "$source" ];then
    [ -d "$installed" ] && [ ! -L "$installed" ] || say "$path is missing its derived directory" 1
  else
    say "$path has an unsupported derived file type" 2
  fi
  count=$((count+1))
done < "$w/paths"
[ "$(read_git rev-parse --verify 'HEAD^{commit}')" = "$head" ] && cmp -s "$repo/$list" "$w/bundled" ||
  say 'the source changed during measurement' 2
printf 'archive-primary: %s preserved %s derived paths from %s\n' "${package##*/}" "$count" "${archive##*/}"
