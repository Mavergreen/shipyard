#!/bin/sh
# platform: host-agnostic
# spec: tests/package-inputs-test.sh -- validate originals without deleting metadata or masking traversal failures.
set -eu
[ $# -gt 0 ] || { echo 'validate-package-inputs: name at least one original directory' >&2; exit 2; }
w="$(mktemp -d "${TMPDIR:-/tmp}/package-inputs.XXXXXX")"
trap 'st=$?; rm -rf "$w"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
for dir in "$@"; do
  [ -d "$dir" ] && [ -r "$dir" ] || { echo "package-inputs-clean: missing or unreadable input: $dir" >&2; exit 2; }
  original="$(CDPATH='' cd "$dir" && pwd -P)" || exit 2
  find "$original" -name '._*' -print > "$w/findings" || { echo "package-inputs-clean: cannot examine $dir" >&2; exit 2; }
  if [ -s "$w/findings" ]; then
    IFS= read -r first < "$w/findings"
    printf 'package-inputs-clean: AppleDouble contamination in %s\n  fix: correct the input producer; do not strip the file before validation\n' "$first" >&2
    exit 1
  fi
done
finished=1
