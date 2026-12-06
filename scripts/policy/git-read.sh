#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-git-boundary-test.sh -- source observation disables repository hooks and external conversion programs before reading the index/worktree.
set -eu
LC_ALL=C;export LC_ALL
# spec: tests/policy-git-offline-test.sh -- observation cannot fetch missing objects, invoke transports, prompt for credentials or refresh the index.
GIT_NO_LAZY_FETCH=1;GIT_ALLOW_PROTOCOL=;GIT_PROTOCOL_FROM_USER=0;GIT_TERMINAL_PROMPT=0;GIT_OPTIONAL_LOCKS=0
export GIT_NO_LAZY_FETCH GIT_ALLOW_PROTOCOL GIT_PROTOCOL_FROM_USER GIT_TERMINAL_PROMPT GIT_OPTIONAL_LOCKS
[ $# -ge 2 ] && [ -d "$1" ] || exit 2
reader=$(command -v git) || exit 2
case "$reader" in /*);;*)echo 'policy-git: Git must resolve to an absolute trusted tool path' >&2;exit 2;;esac
root=$1;shift;command=$1;shift
# spec: tests/policy-git-history-test.sh -- the version authority uses a fixed set of metadata formats; arbitrary formatting, signature evaluation and writer flags are unavailable.
version_log_args() {
 [ "${1-}" = -1 ] || return 2;shift
 version_log_first=no;version_log_date=no
 if [ "${1-}" = --first-parent ];then version_log_first=yes;shift;fi
 if [ "${1-}" = --date=format-local:%Y%m%d ];then version_log_date=yes;shift;fi
 case "${1-}" in
  --format=%h)[ "$version_log_date" = no ] || return 2;;
  --format=%cd)[ "$version_log_date:$version_log_first" = yes:no ] || return 2;;
  '--format=%cd %h'|'--format=%cd %h %H %P')[ "$version_log_date:$version_log_first" = yes:yes ] || return 2;;
  *)return 2;;
 esac
 shift
 [ $# -ge 1 ] || return 2
 case "$1" in ''|-*)return 2;;esac
 shift
 [ $# = 0 ] || [ "$1" = -- ]
}
ancestry=0;linear_range=;github_repository=0;original_history=0
case "$command" in
 github-repository)
  [ $# = 0 ] || exit 2
  github_repository=1;command=config
  set -- --local --no-includes --get-all remote.origin.url;;
 ancestor|linear-ancestor)
  [ $# = 2 ] || exit 2
  for revision in "$@";do
   case "${#revision}" in 40|64);;*)exit 2;;esac
   case "$revision" in *[!0-9a-f]*)exit 2;;esac
  done
  [ "$command" != linear-ancestor ] || linear_range=$1..$2
  ancestry=1;command=merge-base;set -- --is-ancestor "$@"
  GIT_NO_REPLACE_OBJECTS=1;GIT_GRAFT_FILE=/dev/null
  export GIT_NO_REPLACE_OBJECTS GIT_GRAFT_FILE;;
 # spec: tests/policy-registry-retirement-test.sh -- observe exact immutable first-parent history and changes to the two registry files.
 registry-first-parent|registry-change-commits|grandfathered-change-commits)
  case "$command:$#" in registry-first-parent:1|registry-change-commits:2|grandfathered-change-commits:2);;*)exit 2;;esac
  for revision in "$@";do
   case "${#revision}" in 40|64);;*)exit 2;;esac
   case "$revision" in *[!0-9a-f]*)exit 2;;esac
  done
  case "$command" in
   registry-first-parent)set -- --first-parent --parents "$1" --;;
   registry-change-commits)set -- --first-parent --full-history "$1..$2" -- scripts/product-names scripts/retiring-cross-names;;
   grandfathered-change-commits)set -- --first-parent --full-history "$1..$2" -- scripts/conventions-grandfathered;;
  esac
  command=rev-list
  GIT_NO_REPLACE_OBJECTS=1;GIT_GRAFT_FILE=/dev/null
  export GIT_NO_REPLACE_OBJECTS GIT_GRAFT_FILE;;
 # spec: tests/policy-comment-mutation-test.sh -- archive one full immutable commit for disposable review fixtures.
 archive-commit)
  [ $# = 1 ] || exit 2
  case "${#1}" in 40|64);;*)exit 2;;esac
  case "$1" in *[!0-9a-f]*)exit 2;;esac
  GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
  command=archive;set -- --format=tar "$1";;
 ls-files|check-ignore|rev-parse|ls-tree|status);;
 version-log)
  version_log_args "$@" || exit 2
  command=log;set -- --no-show-signature --no-notes --no-ext-diff --no-textconv --no-patch "$@";;
 # spec: tests/policy-first-push-review-test.sh -- expose original commit lineage and subjects as review data.
 original-review-log)
  [ $# = 1 ] || exit 2
  case "${#1}" in 40|64);;*)exit 2;;esac
  case "$1" in *[!0-9a-f]*)exit 2;;esac
  original_history=1;command=log
  GIT_NO_REPLACE_OBJECTS=1;GIT_GRAFT_FILE=/dev/null
  export GIT_NO_REPLACE_OBJECTS GIT_GRAFT_FILE
  set -- --reverse --no-color --no-show-signature --no-notes --no-ext-diff --no-textconv --no-patch '--format=%H%x09%P%x09%s' "$1" --;;
 proposed-branch-ref)
  [ $# = 1 ] || exit 2
  case "$1" in refs/heads/?*);;*)exit 2;;esac
  command=check-ref-format;;
 version-patch)
  [ "$#" = 3 ] || exit 2
  for revision in "$1" "$2";do
   case "${#revision}" in 40|64);;*)exit 2;;esac
   case "$revision" in *[!0-9a-f]*)exit 2;;esac
  done
  command=diff
  set -- --no-color --no-ext-diff --no-textconv --no-renames --no-indent-heuristic --diff-algorithm=myers --no-relative --src-prefix=a/ --dst-prefix=b/ --output-indicator-new=+ --output-indicator-old=- '--output-indicator-context= ' -U0 "$1" "$2" -- "$3";;
 version-refs)
  [ $# = 0 ] || exit 2
  command=for-each-ref;set -- '--format=%(refname)%09%(objectname)%09%(*objectname)' refs/tags refs/replace;;
 # spec: tests/policy-committed-source-test.sh -- read original blobs without per-file Git invocations or external filters.
 original-blobs)
  [ $# = 0 ] || exit 2
  GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
  command=cat-file;set -- --batch;;
 version-history)
  [ $# = 0 ] || exit 2
  command=rev-list;set -- --parents --format=raw --no-abbrev-commit HEAD --tags;;
 diff|show)set -- --no-ext-diff --no-textconv "$@";;
 tag)
  # spec: tests/policy-git-history-test.sh -- tag is also a writer; accept only the exact query shapes version helpers use.
  case "${1-}" in
   --list) [ $# -le 2 ] || exit 2;case "${2-}" in -*)exit 2;;esac;;
   --merged) [ $# = 2 ] || exit 2;case "$2" in ''|-*)exit 2;;esac;;
   *)echo 'policy-git: tag requires a supported read-only query' >&2;exit 2;;
  esac;;
 *)echo 'policy-git: unsupported read operation' >&2;exit 2;;
esac
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS
cd "$root"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-git.XXXXXX");trap 'rm -rf "$w"' EXIT
rc=0
# spec: tests/policy-git-boundary-test.sh -- config enumeration reads only names; never print or evaluate configured command values.
"$reader" --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null config --null --get-regexp '^filter\..*\.(clean|smudge|process|required)$' > "$w/config" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
# platform: Git's long-established --null protocol separates name/value with newline and
#           records with NUL. Extract only names, so multiline values never become code.
od -An -v -tu1 < "$w/config" > "$w/bytes"
awk '
 BEGIN {reading_key=1}
 {for(i=1;i<=NF;i++) {
   b=$i+0
   if(b==0) {if(reading_key || key=="")bad=1;else print key;key="";reading_key=1;active=0}
   else {active=1;if(reading_key) {if(b==10)reading_key=0;else key=key sprintf("%c",b)}}
 }}
 END {if(active)bad=1;exit bad?2:0}
' "$w/bytes" > "$w/keys" || exit 2
set -- "$command" "$@"
while IFS= read -r key;do
 printf '%s\n' "$key" | awk '/^filter\.[A-Za-z0-9_.-]+\.(clean|smudge|process|required)$/ {ok=1} END {exit !ok}' || { echo 'policy-git: unsupported filter configuration name' >&2;exit 2; }
 case "$key" in *.required)value=false;;*)value=;;esac
 set -- -c "$key=$value" "$@"
done < "$w/keys"
# spec: tests/policy-git-boundary-test.sh -- check-ignore accepts literal filesystem names, not Git pathspec magic.
case "$command" in check-ignore|log);;*)set -- --literal-pathspecs "$@";;esac
[ "$original_history" = 0 ] || set -- --shallow-file /dev/null "$@"
# spec: tests/policy-git-ancestry-test.sh -- a shallow boundary cannot turn unavailable original history into a negative ancestry answer.
if [ "$ancestry" = 1 ];then
 set -- --shallow-file /dev/null "$@"
 rc=0
 read_history() {
  "$reader" --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null -c core.untrackedCache=false -c core.precomposeunicode=false -c core.quotePath=false -c advice.graftFileDeprecated=false "$@"
 }
 read_history "$@" > "$w/ancestry-out" 2> "$w/ancestry-error" || rc=$?
 # spec: tests/policy-git-ancestry-test.sh -- Git 2.43 may return 1 after diagnosing an unreadable intermediate commit.
 if [ ! -s "$w/ancestry-out" ] && [ ! -s "$w/ancestry-error" ];then
  case "$rc" in 1)exit 1;;0)
   [ -n "$linear_range" ] || exit 0
   # spec: tests/policy-git-ancestry-test.sh -- an ancestor can still be advanced by a new merge commit.
   if ! read_history --shallow-file /dev/null rev-list --merges --max-count=1 "$linear_range" -- > "$w/merges" 2> "$w/ancestry-error" ||
      [ -s "$w/ancestry-error" ];then
    cat "$w/ancestry-error" >&2
    exit 2
   fi
   [ -s "$w/merges" ] || exit 0
   awk '/^[0-9a-f]+$/ && (length($0)==40 || length($0)==64) {valid++} END{exit !(NR==1 && valid==1)}' "$w/merges" || exit 2
   exit 3;;
  esac
 fi
 cat "$w/ancestry-error" >&2
 echo 'policy-git: ancestry could not be measured without diagnostics or unexpected output' >&2
 exit 2
fi
if [ "$github_repository" = 1 ];then
 rc=0
 "$reader" --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null -c core.untrackedCache=false -c core.precomposeunicode=false -c core.quotePath=false "$@" > "$w/origins" 2> "$w/origin-error" || rc=$?
 case "$rc" in 0);;1)exit 1;;*)echo 'policy-git: origin metadata is unavailable' >&2;exit 2;;esac
 case "$0" in */*)repository_policy_dir=${0%/*};;*)repository_policy_dir=.;;esac
 repository_policy_dir=$(CDPATH='' cd "$repository_policy_dir" && pwd -P) || exit 2
 tr -d '\000' < "$w/origins" > "$w/clean-origins" || exit 2
 cmp -s "$w/origins" "$w/clean-origins" || { echo 'policy-git: invalid origin metadata' >&2;exit 2; }
 if ! awk -v github_repository_query=origin -f "$repository_policy_dir/github-repository.awk" "$w/origins" > "$w/repository";then
  echo 'policy-git: origin is not one literal supported GitHub repository' >&2;exit 2
 fi
 cat "$w/repository"
 exit 0
fi
"$reader" --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null -c core.untrackedCache=false -c core.precomposeunicode=false -c core.quotePath=false -c advice.graftFileDeprecated=false "$@"
