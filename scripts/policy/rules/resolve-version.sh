#!/bin/sh
# platform: host-agnostic
#   usage: resolve-version.sh [auto|local]
#          Prints this repo's full version (<upstream>-mavericks.N), writing VERSION if it is not
#          there yet. VERSION is a build PRODUCT -- written here, read by cmake and the updater,
#          gitignored, never committed. An existing VERSION is reused as-is: within one CI run, an
#          earlier job already resolved it and every job must agree.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Versioning" --
#       the shipped state lives in tags; container-tools shipped -mavericks.14 while its committed
#       VERSION still said .2, which also made its tag-triggered publish path (tag must equal
#       VERSION) impossible to satisfy.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)"
. "$SELF/lib.sh"          # MAVERICKS_ROOT, upstream_version()

[ "$#" -le 1 ] || { echo 'usage: resolve-version.sh [auto|local]' >&2;exit 2; }
mode="${1:-auto}"
case "$mode" in auto|local) ;; *) echo "resolve-version: unknown mode $mode" >&2;exit 2;; esac
vfile="$MAVERICKS_ROOT/VERSION"
die() { echo "resolve-version: $1" >&2;exit 1; }

# spec: tests/resolve-version-test.sh -- a tracked VERSION is source drift; an untracked build result remains reusable by later jobs.
if [ "$(git -C "$MAVERICKS_ROOT" rev-parse --is-inside-work-tree 2>/dev/null)" = true ]; then
  tracked=$(git -C "$MAVERICKS_ROOT" ls-files -- VERSION) || die "could not determine if VERSION is tracked"
  [ -z "$tracked" ] || die "VERSION is tracked; remove it from source and derive it from the upstream and release tags"
fi
read_version() {
  [ -f "$vfile" ] && [ ! -L "$vfile" ] || die "$vfile must be a regular build result"
  [ -s "$vfile" ] || die "$vfile is empty -- delete it to re-derive"
  LC_ALL=C awk '
    {sub(/^[ \t]*/, "");sub(/[ \t\r]*$/, "")}
    NR==1 && /^[A-Za-z0-9][A-Za-z0-9._+-]*$/ {version=$0}
    END {if(NR!=1 || version=="")exit 1;print version}
  ' "$vfile" || die "$vfile must contain exactly one version"
}
if [ -e "$vfile" ] || [ -L "$vfile" ]; then
  read_version
  exit 0
fi

upfile="${MAVERICKS_UPSTREAM_FILE:-$MAVERICKS_ROOT/UPSTREAM_VERSION}"
[ -f "$upfile" ] || {
  echo "resolve-version: no VERSION and no UPSTREAM_VERSION ($upfile)" >&2
  echo "  UPSTREAM_VERSION is the committed input; VERSION is derived from it plus the shipped tags." >&2
  exit 1
}

derived="$(sh "$SELF/version.sh" "$mode")" || die "the shared version deriver failed"
ver="$(printf '%s\n' "$derived" | LC_ALL=C awk '
  /^FULL=/ {n++; sub(/^FULL=/, "");version=$0}
  END {if(n!=1 || version!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/)exit 1;print version}
')" || die "version.sh did not produce one valid FULL= version"

# spec: tests/resolve-version-test.sh -- concurrent builds publish a complete file once and reuse the first full result.
pending=$(mktemp "$MAVERICKS_ROOT/.VERSION.XXXXXX") || die "could not prepare VERSION"
trap 'rm -f "$pending"' EXIT
printf '%s\n' "$ver" > "$pending" || die "could not write the derived VERSION"
if ! ln "$pending" "$vfile" 2>/dev/null; then
  [ -f "$vfile" ] || die "could not publish VERSION in $MAVERICKS_ROOT"
fi
read_version
