#!/bin/sh
# platform: host-agnostic
#   usage: previous-release-tag.sh [--tag-glob PATTERN] [--before VERSION] [tag-to-exclude] [upstream-glob]
#          Prints the newest existing release tag (<upstream>-mavericks.N by default), or nothing when
#          there is none. Generated release notes use it as the "changed since" baseline. upstream-glob
#          scopes the search to one upstream line ('1.26.*'); pass the tag being published so a
#          tag-triggered build compares against its PREDECESSOR, not itself. --tag-glob (same spelling
#          assert_appcast_upgradeable.sh uses) replaces the default "*-mavericks.*" pattern VERBATIM,
#          for a product whose tags are not <upstream>-mavericks.N (shipyard/magic-trackpad2 tag
#          vX.Y.Z, porthole tags YYYYMMDD.N) -- the two are mutually exclusive.
#          --before selects only tags strictly older than the supplied release version.
# spec: scripts/lib/vercmp.sh "numeric()" -- ver_cmp/comparison_key are the one comparator this and
#       gen_appcast.sh both use, so "which tag is highest" cannot drift between them.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib.sh"          # numeric(), ver_cmp(), comparison_key()

pattern=""; tag_glob=no; before=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tag-glob) pattern="${2:?previous-release-tag: --tag-glob needs a pattern}"; tag_glob=yes; shift 2 ;;
    --before) before="${2:?previous-release-tag: --before needs a version}"; shift 2 ;;
    -*) echo "previous-release-tag: unknown argument: $1" >&2; exit 2 ;;
    *) break ;;
  esac
done

exclude="${1:-}"
if [ -z "$pattern" ]; then
  pattern="*-mavericks.*"
  [ -z "${2:-}" ] || pattern="${2}-mavericks.*"
else
  [ -z "${2:-}" ] || {
    echo "previous-release-tag: --tag-glob and a positional upstream-glob are mutually exclusive" >&2
    exit 2
  }
fi

before_key=""
if [ -n "$before" ]; then
  if [ "$tag_glob" = yes ]; then before=${before#v}; fi
  before_key="$(comparison_key "$before")"
  numeric "$before_key" || {
    echo "previous-release-tag: cannot order --before version $before" >&2
    exit 2
  }
fi

best_tag=""; best_key=""
tags="$(git tag --list "$pattern")" || {
  echo 'previous-release-tag: cannot read release tags' >&2
  exit 2
}
while IFS= read -r t; do
  [ -n "$t" ] && [ "$t" != "$exclude" ] || continue
  # spec: tests/previous-release-tag-test.sh "v-collision" -- a leading "v" is stripped ONLY under
  #       --tag-glob; stripping it unconditionally would let a stray v-prefixed tag collide with the
  #       real -mavericks.N tag it sits beside.
  if [ "$tag_glob" = yes ]; then k="$(comparison_key "${t#v}")"; else k="$(comparison_key "$t")"; fi
  numeric "$k" || continue
  if [ -z "$best_key" ] || [ "$(ver_cmp "$k" "$best_key")" = 1 ]; then
    if [ -n "$before_key" ] && [ "$(ver_cmp "$k" "$before_key")" != -1 ]; then continue; fi
    best_key="$k"; best_tag="$t"
  fi
done <<EOF
$tags
EOF

[ -z "$best_tag" ] || printf '%s\n' "$best_tag"
