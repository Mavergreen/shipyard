#!/bin/sh
# platform: host-agnostic
#   usage: vendored-trees-test.sh
#          A tree declared "- vendored:<path>: <component>: <reason>" is what lib/vendored.sh lists and
#          filters out, and deviations.sh refuses a declaration that is not one path and its component.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
SC="$here/../scripts"
passed=
work="$(mktemp -d "${TMPDIR:-/tmp}/vendored-trees.XXXXXX")"  # template: 10.9 BSD mktemp requires one
trap 'rc=$?; rm -rf "$work"; [ "$rc" -ne 0 ] || [ -n "$passed" ] || rc=1; exit $rc' EXIT

DECL='- vendored:vendor/up: up: an unmodified upstream tree, refreshed only by script'
PIN='REF=v1.0
DIGEST=0123456789abcdef0123456789abcdef01234567
TREE_SHA256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'

vendor() {  # $1 = dir: an upstream tree
  mkdir -p "$1/vendor/up"
  printf '#!/bin/sh\necho upstream\n' > "$1/vendor/up/tool.sh"
  printf 'upstream things to do\n' > "$1/vendor/up/TODO"
}
pin() {  # $1 = dir, $2 = the pin's text
  mkdir -p "$1/components/up"; printf '%s\n' "$2" > "$1/components/up/version"
}

# spec: scripts/lib/vendored.sh -- a small repo holding the vendored tree, declared or not.
small() {  # $1 = dir, $2 = declare|bare
  mkdir -p "$1/scripts"
  printf '#!/bin/sh\n# platform: host-agnostic\necho ok\n' > "$1/scripts/base.sh"
  printf '# x\n\n## Conformance deviations\n\n' > "$1/INGREDIENTS.md"
  [ "$2" = bare ] || printf '%s\n' "$DECL" >> "$1/INGREDIENTS.md"
  vendor "$1"; pin "$1" "$PIN"
  (cd "$1" && git init -q && git add -A) >/dev/null 2>&1
}
small "$work/s-decl" declare
small "$work/s-bare" bare

out="$(sh "$SC/lib/vendored.sh" --list "$work/s-decl")"
[ "$out" = "vendor/up up" ] || { echo "FAIL: --list should print 'vendor/up up': $out"; exit 1; }
out="$(printf 'vendor/up/a.c\nvendor/upper/b.c\n100644 x 0\tvendor/up/c.sh\nscripts/base.sh\n' | sh "$SC/lib/vendored.sh" "$work/s-decl")"
[ "$out" = "$(printf 'vendor/upper/b.c\nscripts/base.sh')" ] || { echo "FAIL: the filter keeps only what lies outside vendor/up: $out"; exit 1; }

# spec: scripts/deviations.sh -- vendored: names one path, never a glob, and its component.
for bad in '- vendored:vendor/*: up: a glob' '- vendored: up: unscoped' '- vendored:vendor/up: no component given' '- vendored:/vendor/up: up: absolute'; do
  printf '## Conformance deviations\n%s\n' "$bad" > "$work/s-bare/INGREDIENTS.md"
  if out="$(sh "$SC/deviations.sh" "$work/s-bare" 2>&1)"; then echo "FAIL: deviations.sh must refuse [$bad]: $out"; exit 1; fi
done

passed=1; echo "PASS: vendored-trees-test"
