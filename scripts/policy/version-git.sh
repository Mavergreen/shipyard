#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-release-inputs-test.sh -- version helpers see frozen metadata while all Git queries use the shared guarded reader.
set -eu
trap 'rc=$?;if [ "$rc" != 0 ] && [ -n "${SHIPYARD_VERSION_GIT_ERRORS-}" ];then printf "%s\n" "$rc" >> "$SHIPYARD_VERSION_GIT_ERRORS";fi;exit "$rc"' EXIT
[ "${1-}" = -C ] && [ $# -ge 3 ] || exit 2
requested=$(CDPATH='' cd "$2" && pwd -P) || exit 2
[ "$requested" = "$SHIPYARD_VERSION_METADATA_ROOT" ] || exit 2
shift 2
if [ "${1-}" = log ];then shift;set -- version-log "$@";fi
PATH=$SHIPYARD_VERSION_REAL_PATH;export PATH
rc=0;sh "$SHIPYARD_VERSION_READER" "$SHIPYARD_VERSION_SOURCE_ROOT" "$@" || rc=$?
exit "$rc"
