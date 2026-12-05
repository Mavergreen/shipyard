#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-installed-helper-output-test.sh -- inspect the helper that the base installed on the selected volume.
set -eu
usage() {
 echo 'usage: installed-helper.sh mavergreen-version|mavergreen-list|mavergreen-check|mavergreen-link|mavergreen-unlink|mavergreen-select|mavergreen-uninstall|mavergreen-system-replace|mavergreen-system-restore|mavergreen-slim --root VOLUME [ARGS...]' >&2
 exit 2
}
[ $# -ge 3 ] && [ "$2" = --root ] && [ -d "$3" ] || usage
operation=$1
volume=$(CDPATH='' cd "$3" && pwd -P) || exit 2
shift 3
case "$operation" in
 mavergreen-version|mavergreen-list|mavergreen-check) [ $# -eq 0 ] || usage;;
 mavergreen-link|mavergreen-unlink|mavergreen-uninstall|mavergreen-system-replace|mavergreen-system-restore) [ $# -eq 1 ] || usage;;
 mavergreen-select) [ $# -ge 1 ] && [ $# -le 2 ] || usage;;
 mavergreen-slim)
  case "${1-}" in
   status|on|off) [ $# -eq 1 ] || usage;;
   apply) [ $# -eq 2 ] || usage;;
   *) usage;;
  esac;;
 *)usage;;
esac
command_name=${operation#mavergreen-}
helper=${volume%/}/usr/local/bin/mavergreen
[ -f "$helper" ] && [ -x "$helper" ] && [ ! -L "$helper" ] || {
 echo "installed-helper: cannot find the installed helper at $helper" >&2;exit 2;
}
exec /bin/sh "$helper" --root "$volume" "$command_name" "$@"
