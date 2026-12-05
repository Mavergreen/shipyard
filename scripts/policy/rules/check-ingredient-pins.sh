#!/bin/sh
# platform: host-agnostic
#   usage: check-ingredient-pins.sh [caller-workflow-path]
#          Guards the ingredient pin declaration. The notes and the repackage trigger read ONE list
#          (ingredient-pins.sh), so they cannot disagree -- but a list can still be wrong on its own:
#          a typo'd glob that matches nothing, or a caller whose every watched path is own-upstream,
#          both yield silently thinner release notes and a repackage that never fires. A repo with no
#          caller workflow has no ingredients and passes trivially.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)"
caller="${1:-.github/workflows/repackage-on-ingredient-bump.yml}"

if [ ! -f "$caller" ]; then
  echo "check-ingredient-pins: no $caller — repo declares no build ingredients, nothing to check"
  exit 0
fi

w=$(mktemp -d "${TMPDIR:-/tmp}/check-ingredient-pins.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/ingredient-pins.sh" "$caller" > "$w/pins" || exit 2
if [ ! -s "$w/pins" ]; then
  echo "check-ingredient-pins: $caller watches paths, but none expand to a tracked ingredient pin." >&2
  echo "  Either a glob matches nothing (typo?), or every watched path is own-upstream-paths." >&2
  exit 1
fi

tracked_regular() {
  [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] || return 1
  sh "$SELF/policy/git-read.sh" . ls-files --stage -- "$1" > "$w/index" || return 2
  awk -F '\t' 'NR==1 && $1~/^100(644|755) [0-9a-f]+ 0$/ {regular=1} END{exit !(NR==1 && regular)}' "$w/index"
}
status=0
while IFS= read -r pin; do
  # spec: scripts/ingredient-pins.sh -- a path:KEY selects a Git path and a separately owned assignment.
  path="${pin%%:*}"
  rc=0; tracked_regular "$path" || rc=$?
  case "$rc" in
    0);;
    1)echo "check-ingredient-pins: pin '$pin' is not a tracked regular file" >&2;status=1;continue;;
    *)exit 2;;
  esac
  # spec: tests/check-ingredient-pins-test.sh -- Swift release tags and upstream pkg paths have one source at each owner key.
  if [ "$pin" = pins.env:SWIFT_VERSION ]; then
    cp "$path" "$w/swift-pins" || exit 2
    rc=0
    LC_ALL=C awk -f "$SELF/policy/rules/swift-pin-derivation.awk" "$w/swift-pins" > "$w/swift-result" || rc=$?
    cmp -s "$path" "$w/swift-pins" || { echo 'check-ingredient-pins: Swift pin source changed during inspection' >&2;exit 2; }
    cat "$w/swift-result"
    case "$rc" in 0);;1)status=1;;*)exit 2;;esac
  fi
  # spec: tests/check-ingredient-pins-test.sh -- canonical git clone pins require a paired Renovate capture.
  rc=0; grep -Eq '^[[:blank:]]*(export[[:blank:]]+)?REPO=' "$path" || rc=$?
  case "$rc" in 0);;1)continue;;*)exit 2;;esac
  config=.github/renovate.json
  rc=0; tracked_regular "$config" || rc=$?
  case "$rc" in
    0);;
    1)printf 'check-ingredient-pins: %s requires one git-refs manager in tracked %s\n' "$pin" "$config" >&2;status=1;continue;;
    *)exit 2;;
  esac
  # platform: the CI Renovate reader handles config matching. Ordinary tracked pins need only the native shell tools.
  if ! command -v python3 >/dev/null 2>&1 ||
     ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 6))' >/dev/null 2>&1; then
    printf 'check-ingredient-pins: cannot verify git-refs manager for %s without Python 3.6 or newer in the repository CI environment\n' "$pin" >&2
    exit 2
  fi
  rc=0
  python3 "$SELF/renovate-link.py" --verify-git-ref "$SELF/.." "$path" || rc=$?
  case "$rc" in 0);;1)status=1;;*)exit 2;;esac
done < "$w/pins"

[ "$status" -ne 0 ] || printf 'check-ingredient-pins: ok — %s\n' "$(tr '\n' ' ' < "$w/pins")"
exit "$status"
