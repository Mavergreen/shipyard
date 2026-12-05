#!/bin/sh
# platform: host-agnostic -- LLVM's otool reads the same Mach-O dependency records on each build host.
# spec: tests/updater-dependencies-test.sh -- verify the updater's known system and Sparkle dependencies on every slice.
set -eu
[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/mach-nm.sh"
if [ -z "${OTOOL:-}" ]; then
  case "${SHIPYARD_UPDATER_COMPILER:-}" in
    */*)
      sibling="${SHIPYARD_UPDATER_COMPILER%/*}/llvm-otool"
      if [ -x "$sibling" ]; then OTOOL="$sibling"; fi ;;
  esac
fi
reader=$(shipyard_mach_tool otool) || exit 4
if ! loads=$(LC_ALL=C "$reader" -arch all -L "$1"); then
  printf 'updater-dependencies: cannot read Mach-O dependencies of %s\n' "$1" >&2
  exit 4
fi
printf '%s\n' "$loads" | LC_ALL=C awk '
  function finish_slice() {
    if (headers && !dependencies) malformed = 1
    dependencies = 0
  }
  /^[^[:space:]].*:$/ {
    finish_slice()
    headers++
    next
  }
  /^[[:space:]]+[^[:space:]]/ {
    dependency = $0
    sub(/^[[:space:]]+/, "", dependency)
    if (!headers || !sub(/ \(compatibility version [^()]+\)$/, "", dependency)) {
      malformed = 1
      next
    }
    dependencies++
    if (dependency ~ /^\/(usr\/lib|System\/Library)\// ||
        dependency ~ /^@rpath\/Sparkle[.]framework\/(Versions\/A\/)?Sparkle$/ ||
        dependency ~ /^@executable_path\/\.\.\/Frameworks\/Sparkle[.]framework\/(Versions\/A\/)?Sparkle$/) next
    print "updater-dependencies: unexpected dependency " dependency > "/dev/stderr"
    unexpected = 1
    next
  }
  NF { malformed = 1 }
  END {
    finish_slice()
    if (!headers || malformed) {
      print "updater-dependencies: incomplete Mach-O dependency records" > "/dev/stderr"
      exit 4
    }
    exit unexpected
  }
'
