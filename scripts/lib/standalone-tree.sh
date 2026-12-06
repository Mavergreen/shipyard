# platform: host-agnostic
#   usage: . scripts/lib/standalone-tree.sh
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
  case "$_st_short" in ''|-*|*[!a-z0-9-]*) return 1 ;; esac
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

# spec: tests/derive-pkg-tree-test.sh -- paths name archive members and real parent directories.
shipyard_standalone_relative_path() {
  case "/$1/" in *//*|*/./*|*/../*) return 1;; esac
}

# spec: tests/derive-pkg-tree-test.sh -- staging and package measurement agree on bundle-list syntax and declared requirements.
shipyard_standalone_declared_bundles() (
  list=$1
  requirements=$2
  invalid() { printf '%s\n' "$1" >&2; exit "$2"; }
  while read -r short path extra || [ -n "$short" ]; do
    [ -n "$short" ] || continue
    [ -n "$path" ] && [ -z "$extra" ] ||
      invalid "$list: '$short${path:+ $path}${extra:+ $extra}' is not 'SHORT PATH'" 2
    case "$short" in -*|*[!a-z0-9-]*) invalid "$list: '$short' is not a short name" 2 ;; esac
    shipyard_standalone_relative_path "$path" || invalid "$list: $short: '$path' is not a path inside the tree" 2
  done < "$list"
  while read -r short path || [ -n "$short" ]; do
    [ -n "$short" ] || continue
    case "$requirements" in
      *" $short "*) ;;
      *) invalid "$short: bundled by $list, but not among the product's requires (${requirements# })" 1 ;;
    esac
  done < "$list"
)

shipyard_standalone_real_directory() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -d "$1" ]; }
}

shipyard_standalone_real_parents() (
  parent=$1
  remaining=$2
  while :; do
    case "$remaining" in
      */*)
        parent="$parent/${remaining%%/*}"
        shipyard_standalone_real_directory "$parent" || exit 1
        remaining=${remaining#*/};;
      *) exit 0;;
    esac
  done
)

# spec: tests/derive-pkg-tree-test.sh -- a removed bundle can become the canonical relative link to its declared installed requirement.
shipyard_standalone_required_sibling_link() (
  [ -L "$3" ] || exit 1
  parent=$(dirname "$1") || exit 1
  prefix=../
  while [ "$parent" != . ]; do
    prefix=../$prefix
    parent=$(dirname "$parent") || exit 1
  done
  target=$(readlink "$3" && printf '.') || exit 1
  [ "$target" = "$prefix$2
." ]
)

# spec: tests/stage-standalone-test.sh -- resolve a product link inside a supplied tree, with standard system targets allowed.
shipyard_standalone_resolve_link() (
  link_root=$1
  pending=$2
  namespace=$3
  resolved=
  hops=0
  while [ -n "$pending" ];do
    component="${pending%%/*}"
    case "$pending" in */*) pending="${pending#*/}" ;; *) pending= ;; esac
    case "$component" in
      ''|.) continue ;;
      ..) [ -n "$resolved" ] || exit 1; resolved="${resolved%/*}"; continue ;;
    esac
    next="$resolved/$component"
    if [ -L "$link_root$next" ];then
      hops=$((hops + 1))
      [ "$hops" -le 40 ] || exit 1
      target="$(readlink "$link_root$next")" || exit 1
      case "$target" in
        /System/*|/bin/*|/sbin/*|/usr/bin/*|/usr/sbin/*|/usr/lib/*)
          system="$target${pending:+/$pending}"
          case "$system/" in *"/./"*|*"/../"*) exit 1 ;; esac
          printf '%s\n' "$system"; exit 0 ;;
        /*) [ "$namespace" = volume ] || exit 1; resolved= ;;
      esac
      pending="$target${pending:+/$pending}"
    else
      [ -e "$link_root$next" ] || exit 1
      [ -z "$pending" ] || [ -d "$link_root$next" ] || exit 1
      resolved=$next
    fi
  done
  printf '%s\n' "${resolved:-/}"
)

# spec: tests/policy-publisher-artifact-coherence-test.sh -- the artifact and publisher checks share the delivered Markdown section boundary.
shipyard_standalone_notes_section() {
  LC_ALL=C awk '
    {sub(/\r$/, "")}
    /^[ \t]*[`][`][`]/ || /^[ \t]*~~~/ {fenced=!fenced; if(in_section) in_section=0; next}
    !fenced && /^### Standalone archive[ \t]*$/ {section_count++; in_section=1}
    in_section && !/^### Standalone archive[ \t]*$/ && (/^##*[ \t]/ || /^---[ \t]*$/) {in_section=0}
    in_section {body=body $0 "\n"}
    END {
      if(section_count>1) print "duplicate"
      else if(!section_count) print "none"
      else printf "%s", body
    }
  ' "$1"
}

shipyard_standalone_notes_archive() {
  LC_ALL=C awk -F '[`]' '
    NR==2 && $1=="- " && $2~/^[A-Za-z0-9][A-Za-z0-9._+-]*[.]tar[.]gz$/ {print $2}
  '
}

shipyard_standalone_notes_requirement() {
  LC_ALL=C awk '
    /^- It requires / {line=$0; count++}
    END { if(count>1) print "invalid"; else print line }
  '
}

# spec: tests/release-notes-test.sh -- the generator and artifact reader use identical archive contents to render the section.
shipyard_standalone_notes() (
  archive=$1; version=$2; short=${3:-}; requirements=${4:-}
  standalone_notes_error() { printf 'release-notes: %s\n' "$1" >&2; exit 1; }
  sa_name="${archive##*/}"
  sa_short="${sa_name%-"$version"-macos-*.tar.gz}"
  case "$sa_name" in
    "$sa_short-$version-macos-universal.tar.gz"|"$sa_short-$version-macos-x86_64.tar.gz"|"$sa_short-$version-macos-arm64.tar.gz") ;;
    *) standalone_notes_error "--standalone $archive is not named SHORT-$version-macos-ARCH.tar.gz (ARCH universal, x86_64 or arm64), so it is not this release's standalone archive" ;;
  esac
  case "$sa_short" in
    ''|-*|*[!a-z0-9-]*) standalone_notes_error "--standalone $archive does not begin with a short name" ;;
  esac
  if [ -n "$short" ] && [ "$sa_short" != "$short" ]; then standalone_notes_error "--standalone $archive is $sa_short's archive, not --short $short's"; fi
  [ -f "$archive" ] && [ -r "$archive" ] || standalone_notes_error "--standalone $archive cannot be read"
  sa_top="$sa_short-$version"
  sa_list="$(tar -tzf "$archive" 2>/dev/null)" || standalone_notes_error "--standalone $archive cannot be listed as a gzipped tar"
  sa_bin="$(printf '%s\n' "$sa_list" | LC_ALL=C awk -v p="$sa_top/bin/" '
    { sub(/^\.\//, "") }
    index($0, p) == 1 { r = substr($0, length(p) + 1); if (r != "" && r !~ /\//) print r }' | LC_ALL=C sort -u)"
  sa_apps="$(printf '%s\n' "$sa_list" | LC_ALL=C awk -v p="$sa_top/" '
    { sub(/^\.\//, "") }
    index($0, p) == 1 { r = substr($0, length(p) + 1); sub(/\/.*/, "", r); if (r ~ /\.app$/) print r }' | LC_ALL=C sort -u)"
  printf '%s\n' "$sa_list" | LC_ALL=C awk -v t="$sa_top" '{ sub(/^\.\//, ""); sub(/\/$/, "") } $0 == t || index($0, t "/") == 1 { f = 1 } END { exit !f }' \
    || standalone_notes_error "--standalone $archive has no top directory $sa_top/"
  section="$(printf '### Standalone archive\n- `%s` unpacks anywhere and runs from there, with no installer and no root.\n' "$sa_name")"
  sa_run="$(printf '%s\n' "$sa_bin" | awk -v t="$sa_top" '
    NF { c[++n] = "`" $0 "`" }
    END {
      if (n == 1) { printf "- Run `%s/bin/%s`.\n", t, substr(c[1], 2, length(c[1]) - 2); exit }
      if (n == 0) exit
      m = (n > 5) ? 5 : n; s = c[1]
      for (i = 2; i <= m; i++) s = s ((i == m && n <= 5) ? " and " : ", ") c[i]
      if (n > 5) s = s " and " (n - 5) " more"
      printf "- Its commands are in `%s/bin/`: %s.\n", t, s
    }')"
  sa_open="$(printf '%s\n' "$sa_apps" | awk -v t="$sa_top" 'NF { printf "- Open `%s/%s`.\n", t, $0 }')"
  [ -z "$sa_run" ] || section="$section
$sa_run"
  [ -z "$sa_open" ] || section="$section
$sa_open"
  if [ -n "$requirements" ];then
    sa_requires="$(printf '%s\n' "$requirements" | LC_ALL=C awk '
      NF { if (n++) printf ", "; printf "`%s`", $0 }
    ')"
    section="$section
- It requires $sa_requires."
  fi
  section="$section
- It has no updater: install the pkg, or download a newer archive, to update."
  printf '%s\n' "$section"
)
