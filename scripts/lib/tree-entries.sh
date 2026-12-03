# platform: host-agnostic
# spec: tests/policy-tree-coverage-test.sh -- complete tree readers must refuse entry types their models cannot represent, while retaining regular files, directories and links.
shipyard_assert_known_tree_entries() {
  [ $# = 2 ] && [ -d "$1" ] || return 2
  _shipyard_entry_root=$(CDPATH='' cd "$1" && pwd -P) || return 2
  find "$_shipyard_entry_root" ! -type d ! -type f ! -type l -print > "$2" || return 2
  [ ! -s "$2" ] || { printf 'tree-entries: unsupported filesystem entry type\n' >&2;return 2; }
}
