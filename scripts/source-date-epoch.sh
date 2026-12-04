#!/bin/sh
# platform: host-agnostic
#   usage: source-date-epoch.sh
#          Prints the timestamp every packaged artifact is stamped with: $SOURCE_DATE_EPOCH when set
#          (a non-negative integer, else exit 2); else the commit time of HEAD in $MAVERICKS_ROOT when
#          that is a git work tree; else the commit time of HEAD in the current directory's repo, saying
#          on stderr which repo's time it took. Exit 1, naming SOURCE_DATE_EPOCH, when none is available.
set -eu
if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
  case "$SOURCE_DATE_EPOCH" in
    *[!0-9]*) echo "source-date-epoch: SOURCE_DATE_EPOCH is not a non-negative integer: $SOURCE_DATE_EPOCH" >&2; exit 2 ;;
  esac
  echo "$SOURCE_DATE_EPOCH"; exit 0
fi
# spec: tests/source-date-epoch.bats -- a surrounding Git invocation cannot point the epoch read at another repository.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
GIT_NO_REPLACE_OBJECTS=1; GIT_GRAFT_FILE=/dev/null
GIT_NO_LAZY_FETCH=1; GIT_ALLOW_PROTOCOL=; GIT_TERMINAL_PROMPT=0
export GIT_NO_REPLACE_OBJECTS GIT_GRAFT_FILE GIT_NO_LAZY_FETCH GIT_ALLOW_PROTOCOL GIT_TERMINAL_PROMPT
commit_epoch() {
  value="$(git -C "$1" -c log.showSignature=false log -1 --format=%ct HEAD -- 2>/dev/null)" || return 1
  case "$value" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s\n' "$value"
}
if [ -n "${MAVERICKS_ROOT:-}" ] && [ "$(git -C "$MAVERICKS_ROOT" rev-parse --is-inside-work-tree 2>/dev/null)" = true ] \
  && t="$(commit_epoch "$MAVERICKS_ROOT")"; then
  echo "$t"; exit 0
fi
if [ -n "${MAVERICKS_ROOT:-}" ]; then
  echo "source-date-epoch: MAVERICKS_ROOT=$MAVERICKS_ROOT is not a git work tree with history; trying the current directory" >&2
fi
if top="$(git rev-parse --show-toplevel 2>/dev/null)" && t="$(commit_epoch .)"; then
  echo "source-date-epoch: no SOURCE_DATE_EPOCH; using the commit time of $top" >&2
  echo "$t"; exit 0
fi
echo "source-date-epoch: no SOURCE_DATE_EPOCH and no git history to take a commit time from; export SOURCE_DATE_EPOCH" >&2
exit 1
