# platform: host-agnostic
#   usage: . scripts/lib/standalone-tree.sh
#          shipyard_standalone_parents ROOT REL
#                                              reject symlink parents from ROOT down to REL's parent
#          shipyard_bundled_path PATH         accept a relative dependency path, allowing spaces
#                                              only in a top-level app's name
#          shipyard_standalone_top ARCHIVE     ARCHIVE's basename, SHORT-VERSION-macos-ARCH.tar.gz (ARCH
#                                              universal, x86_64 or arm64; SHORT runs to the first hyphen
#                                              before a digit), prints "TOP SHORT", TOP its one top directory
#                                              SHORT-VERSION; 1 for any other name
#          shipyard_standalone_pkg_path SHORT REL
#                                              the pkg's path, relative to /, for REL, relative to the
#                                              archive's TOP: <Name>.app at the top and what it holds go to
#                                              Applications/, everything else to the product's tree
#                                              usr/local/mavergreen/SHORT/; an empty REL prints that tree
#          shipyard_standalone_entry_pkg_path ARCHIVE ENTRY
#                                              the pkg's path for ENTRY, a path inside ARCHIVE that starts
#                                              with its TOP/; 1, printing nothing, for any other entry or name
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Standalone archive" -- the archive
#       is the pkg's tree; stage_pkg_from_archive.sh places the tree and its apps by these, and conformance
#       matches deviations against an archive entry by them.

shipyard_standalone_top() {
  case "$1" in
    *-macos-universal.tar.gz|*-macos-x86_64.tar.gz|*-macos-arm64.tar.gz) _st_top="${1%-macos-*.tar.gz}" ;;
    *) return 1 ;;
  esac
  _st_short="$(printf '%s\n' "$_st_top" | sed 's/-[0-9].*//')"
  # platform: bash 3.2 (/bin/sh on 10.9 and on macOS) matches a range in a shell pattern by the locale's
  #           collation: under en_US.UTF-8, a-z holds A to Y and A-Z holds b to z, so one case is spelled out (QUEUE 408)
  case "$_st_short" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) return 1 ;; esac
  [ "$_st_short" != "$_st_top" ] || return 1
  printf '%s %s\n' "$_st_top" "$_st_short"
}

shipyard_standalone_pkg_path() {
  case "$2" in
    '') printf 'usr/local/mavergreen/%s\n' "$1" ;;
    *.app|*.app/*)
      case "${2%%/*}" in
        *.app) printf 'Applications/%s\n' "$2" ;;
        *) printf 'usr/local/mavergreen/%s/%s\n' "$1" "$2" ;;
      esac ;;
    *) printf 'usr/local/mavergreen/%s/%s\n' "$1" "$2" ;;
  esac
}

shipyard_standalone_entry_pkg_path() {
  _st_ts="$(shipyard_standalone_top "$1")" || return 1
  _st_t="${_st_ts% *}"
  case "$2" in
    "$_st_t"/?*) shipyard_standalone_pkg_path "${_st_ts#* }" "${2#"$_st_t"/}" ;;
    *) return 1 ;;
  esac
}

shipyard_bundled_path() {
  case "/$1/" in *//*|*/./*|*/../*|*[[:cntrl:]]*) return 1 ;; esac
  case "${1%%/*}" in
    *.app) [ "$1" != "${1#*/}" ] || return 0
           case "${1#*/}" in *' '*) return 1 ;; esac ;;
    *) case "$1" in *' '*) return 1 ;; esac ;;
  esac
  return 0
}

# spec: tests/derive-pkg-tree-test.sh, tests/stage-pkg-from-archive-test.sh
shipyard_standalone_parents() {
  _st_base=$1 _st_rest=$2
  while :; do
    [ ! -L "$_st_base" ] || { echo "$2: symlink parent $_st_base" >&2; return 1; }
    [ "${_st_rest#*/}" != "$_st_rest" ] || return 0
    _st_base="$_st_base/${_st_rest%%/*}"
    _st_rest=${_st_rest#*/}
  done
}
