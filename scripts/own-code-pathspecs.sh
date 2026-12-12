#!/bin/sh
# platform: host-agnostic
#   usage: own-code-pathspecs.sh [--root DIR] [--pins]
#          Prints, one per line, the git pathspecs that separate a repo's own code from its pins. By
#          default the :(exclude,...) pathspecs removing everything that is not own code:
#          UPSTREAM_VERSION, components/*/version, components/*/*sha256 (a digest beside a
#          component's version is part of that pin), ingredients/**, .github/**, tests/**,
#          **/testdata/**, release-notes/**, top-level *.md, each file declared-state.sh names, each ingredient-pins.sh
#          path (run from DIR) but a "path:KEY" one, and each INGREDIENTS.md "## Conformance deviations"
#          "- pin:<glob>: <reason>" and "- self-upstream-exclude:<glob>: <reason>". With --pins, the
#          positive pathspecs of the pins instead: UPSTREAM_VERSION, components/*/version,
#          components/*/*sha256, **/go.mod, **/go.sum, ingredients/**, each declared-state file, each ingredient-pins.sh path, :KEY stripped, and
#          each pin: glob. A "path:KEY" file is a pin only where its diff moves literal assignments,
#          which a pathspec cannot say: check-release-version.sh reads that diff. Likewise a go.mod
#          is a pin only where its diff moves require versions alone.
#          Exit 2 when declared-state.sh, deviations.sh or ingredient-pins.sh refuses.
# spec: scripts/self-upstream-version.sh -- the one list its version and the release-notes checks share.
# spec: tests/own-code-pathspecs-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"

usage() { echo "usage: own-code-pathspecs.sh [--root DIR] [--pins]" >&2; exit 2; }

ROOT="."; PINS=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || usage; ROOT="${2%/}"; shift 2 ;;
    --pins) PINS=1; shift ;;
    *) echo "own-code-pathspecs: unknown option $1" >&2; usage ;;
  esac
done

_tmp="${TMPDIR:-/tmp}"
work="$(mktemp -d "${_tmp%/}/own-code-pathspecs.XXXXXX")"; trap 'rm -rf "$work"' EXIT

if ! sh "$SELF/declared-state.sh" "$ROOT" > "$work/decl" 2>"$work/err"; then
  cat "$work/err" >&2
  echo "own-code-pathspecs: $ROOT/INGREDIENTS.md has a malformed \"## Declared state\" declaration" >&2
  exit 2
fi

_rc=0
(cd "$ROOT" && sh "$SELF/ingredient-pins.sh") > "$work/ipins" 2>"$work/err" || _rc=$?
if [ "$_rc" != 0 ]; then
  cat "$work/err" >&2
  echo "own-code-pathspecs: ingredient-pins.sh failed in $ROOT" >&2
  exit 2
fi

if ! sh "$SELF/deviations.sh" "$ROOT" > "$work/devs" 2>"$work/err"; then
  cat "$work/err" >&2
  echo "own-code-pathspecs: $ROOT/INGREDIENTS.md declares a conformance deviation that deviations.sh refuses (it says why, above)" >&2
  exit 2
fi

if [ "$PINS" = 1 ]; then
  printf '%s\n' ':(glob)UPSTREAM_VERSION' ':(glob)components/*/version' ':(glob)components/*/*sha256' ':(glob)**/go.mod' ':(glob)**/go.sum' ':(glob)ingredients/**'
  cut -f2 "$work/decl" | sed 's/:.*//; s/^/:(literal)/'
  sed 's/:.*//; s/^/:(literal)/' "$work/ipins"
  while read -r check glob _; do
    [ "$check" = pin ] || continue
    printf ':(glob)%s\n' "$glob"
  done < "$work/devs"
  exit 0
fi

for p in UPSTREAM_VERSION 'components/*/version' 'components/*/*sha256' '**/go.sum' 'ingredients/**' '.github/**' 'tests/**' '**/testdata/**' 'release-notes/**' '*.md'; do
  printf ':(exclude,glob)%s\n' "$p"
done
cut -f2 "$work/decl" | sed 's/:.*//; s/^/:(exclude,literal)/'
grep -v ':' "$work/ipins" | sed 's/^/:(exclude,literal)/' || :

while read -r check glob _; do
  case "$check" in pin|self-upstream-exclude) printf ':(exclude,glob)%s\n' "$glob" ;; esac
done < "$work/devs"
