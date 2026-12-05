#!/bin/sh
# platform: host-agnostic -- GNU tar on Linux, bsdtar on macOS; stevedore reads the requires
#   usage: stage_pkg_from_archive.sh [--repo DIR] [--requires SHORT[>=FLOOR]]... [--pkg-only SRC=DEST]...
#                                    ARCHIVE BUNDLED_LIST STAGED_ROOT
#          The archive-first entry to the pkg: ARCHIVE, SHORT-VERSION-macos-ARCH.tar.gz, is judged by
#          check-standalone-archive.sh (--repo DIR, default ., whose standalone-text deviations it
#          honours, unused ones left to conformance; given --requires, against a manifest declaring
#          them), then unpacked, and derive_pkg_tree.sh makes STAGED_ROOT/usr/local/mavergreen/SHORT
#          from its SHORT-VERSION/ with BUNDLED_LIST, the --requires and the --pkg-only paths. Each app
#          at the archive's top, <Name>.app, goes to STAGED_ROOT/Applications/<Name>.app, and a bin/
#          link to ../<Name>.app/... becomes /Applications/<Name>.app/...: the inverse of
#          stage_standalone.sh. STAGED_ROOT is then what stage_product.sh takes as --stage, given the
#          same --requires, and build_component_pkg.sh as --root. Exit 1 when the checker refuses
#          ARCHIVE, the derivation fails, or STAGED_ROOT already holds the product's tree or one of its
#          apps; 2 on a usage or naming error, a bad --requires or a bad BUNDLED_LIST.
# spec: tests/stage-pkg-from-archive-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/requires.sh"
. "$SELF/lib/standalone-tree.sh"
usage='usage: stage_pkg_from_archive.sh [--repo DIR] [--requires SHORT[>=FLOOR]]... [--pkg-only SRC=DEST]... ARCHIVE BUNDLED_LIST STAGED_ROOT'
die() { echo "stage_pkg_from_archive: $1" >&2; exit "$2"; }
nl='
'
repo=.; REQ=""; ADD=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo|--requires|--pkg-only) [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; } ;;
  esac
  case "$1" in
    --repo) repo="$2"; shift 2 ;;
    --requires)
      mavergreen_require_short "$2" > /dev/null || die "--requires '$2' names no product" 2
      REQ="$REQ$2$nl"; shift 2 ;;
    --pkg-only) ADD="$ADD$2$nl"; shift 2 ;;
    --) shift; break ;;
    -*) echo "$usage" >&2; exit 2 ;;
    *) break ;;
  esac
done
[ $# -eq 3 ] || { echo "$usage" >&2; exit 2; }
ARCHIVE="$1" LIST="$2" ROOT="${3%/}"
[ -n "$ROOT" ] || die 'a non-root stage directory is required' 2
case "$ROOT" in /*) ;; *) ROOT="$PWD/$ROOT" ;; esac
case "$ROOT" in *"$nl"*) die 'the stage path contains a newline' 2 ;; esac
[ -f "$ARCHIVE" ] || die "no archive at $ARCHIVE" 2
[ -f "$LIST" ] || die "no bundled list at $LIST" 2
b="${ARCHIVE##*/}"
case "$b" in
  *-macos-universal.tar.gz|*-macos-x86_64.tar.gz|*-macos-arm64.tar.gz) top="${b%-macos-*.tar.gz}" ;;
  *) die "$b is not named <short>-<version>-macos-<universal|x86_64|arm64>.tar.gz" 2 ;;
esac
P="$(printf '%s\n' "$top" | sed 's/-[0-9].*//')"
case "$P" in ''|-*|*[!a-z0-9-]*) die "$b does not read as <short>-<version>" 2 ;; esac
[ "$P" != "$top" ] || die "$b does not read as <short>-<version>" 2
TP="$(shipyard_standalone_pkg_path "$P" "")"; T="$ROOT/$TP"
{ [ -e "$T" ] || [ -L "$T" ]; } && die "$ROOT already holds $TP" 1

work="$(mktemp -d "${TMPDIR:-/tmp}/stage-pkg-from-archive.XXXXXX")"
: > "$work/published"
created_dirs=
publish_lock=
finished=no
finish_stage() {
  status=$?
  trap - EXIT HUP INT TERM
  if [ "$finished" != yes ];then
    while IFS= read -r path;do
      rm -rf "$path" || status=1
    done < "$work/published"
  fi
  if [ -n "$publish_lock" ];then rmdir "$publish_lock" || status=1;fi
  if [ "$finished" != yes ] && [ -n "$created_dirs" ];then
    while IFS= read -r path;do
      [ -z "$path" ] || rmdir "$path" 2>/dev/null || :
    done <<CREATED
$created_dirs
CREATED
  fi
  chmod -R u+w "$work" 2>/dev/null || :
  rm -rf "$work"
  exit "$status"
}
trap finish_stage EXIT
trap 'exit 1' HUP INT TERM
set -- --repo "$repo" --defer-unused
if [ -n "$REQ" ]; then
  {
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n'
    printf '  <key>product</key>\n  <string>%s</string>\n  <key>requires</key>\n  <array>\n' "$P"
    printf '%s' "$REQ" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's|.*|    <string>&</string>|'
    printf '  </array>\n</dict>\n</plist>\n'
  } > "$work/mavergreen.plist"
  set -- "$@" --plist "$work/mavergreen.plist"
fi
sh "$SELF/check-standalone-archive.sh" "$@" "$ARCHIVE" > "$work/check" 2>&1 && rc=0 || rc=$?
sed 's/^/  /' "$work/check" >&2
case "$rc" in
  0) ;;
  1) die "check-standalone-archive.sh refuses $b; the pkg is derived only from an archive it passes" 1 ;;
  *) die "check-standalone-archive.sh cannot judge $b" 2 ;;
esac

mkdir "$work/x"
tar -xpzf "$ARCHIVE" -C "$work/x"
X="$work/x/$top"
[ -d "$X" ] || die "$b holds no $top/" 1
mkdir "$work/apps"
for app in "$X"/*.app; do
  [ -d "$app" ] && [ ! -L "$app" ] || continue
  n="${app##*/}"; AP="$(shipyard_standalone_pkg_path "$P" "$n")"
  { [ -e "$ROOT/$AP" ] || [ -L "$ROOT/$AP" ]; } && die "$ROOT already holds $AP" 1
  mv "$app" "$work/apps/$n"
done

set --
_ifs="$IFS"; IFS="$nl"
for r in $REQ; do set -- "$@" --requires "$r"; done
for a in $ADD; do set -- "$@" --pkg-only "$a"; done
IFS="$_ifs"
rc=0; sh "$SELF/derive_pkg_tree.sh" "$@" "$X" "$LIST" "$work/tree" || rc=$?
[ "$rc" -eq 0 ] || exit "$rc"

if [ -d "$work/tree/bin" ]; then
  for l in "$work/tree"/bin/*; do
    [ -L "$l" ] || continue
    tg="$(readlink "$l")"
    case "$tg" in
      ../*.app|../*.app/*)
        rest="${tg#../}"; n="${rest%%/*}"
        [ -d "$work/apps/$n" ] || continue
        rm -f "$l"; ln -s "/$(shipyard_standalone_pkg_path "$P" "$rest")" "$l" ;;
    esac
  done
fi

# spec: tests/stage-pkg-from-archive-test.sh -- validate every selected parent before publishing, then roll back only new outputs on failure.
stage_directory() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -d "$1" ]; } ||
    die "stage parent is not a directory: $1" 1
}
stage_directory "$ROOT"
for parent in usr usr/local usr/local/mavergreen;do
  stage_directory "$ROOT/$parent"
done
for app in "$work/apps"/*.app;do
  [ -d "$app" ] || continue
  stage_directory "$ROOT/Applications"
  break
done
if [ ! -d "$ROOT" ];then
  mkdir -p "$(dirname "$ROOT")" && mkdir "$ROOT" || die "cannot create $ROOT" 1
  created_dirs=$ROOT
fi
root_physical="$(CDPATH='' cd "$ROOT" && pwd -P)" || die "cannot resolve $ROOT" 1
[ "$root_physical" != / ] || die 'a non-root stage directory is required' 2
ROOT=$root_physical
T="$ROOT/$TP"
lock_candidate="$ROOT/.shipyard-stage-archive-lock"
(umask 077; mkdir "$lock_candidate") || die "$ROOT is already reserved by a staging operation" 1
publish_lock=$lock_candidate
create_stage_directory() {
  stage_directory "$1"
  [ -d "$1" ] && return 0
  mkdir "$1" || die "cannot create '$1'" 1
  created_dirs="$1
$created_dirs"
}
publish_stage() {
  [ ! -e "$2" ] && [ ! -L "$2" ] || die "stage already holds $2" 1
  printf '%s\n' "$2" >> "$work/published" || die 'cannot record the stage publication' 1
  mv "$1" "$2" || die "cannot publish '$2'" 1
}
for parent in usr usr/local usr/local/mavergreen;do
  create_stage_directory "$ROOT/$parent"
done
for app in "$work/apps"/*.app;do
  [ -d "$app" ] || continue
  create_stage_directory "$ROOT/Applications"
  break
done
publish_stage "$work/tree" "$T"
for app in "$work/apps"/*.app; do
  [ -d "$app" ] || continue
  AP="$(shipyard_standalone_pkg_path "$P" "${app##*/}")"
  publish_stage "$app" "$ROOT/$AP"
done
finished=yes
echo "stage_pkg_from_archive: staged $P from $b into $ROOT" >&2
