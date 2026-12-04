#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-installed-helper-output-test.sh -- inspect the helper that the base installed on the selected volume.
set -eu
[ $# -eq 3 ] && [ "$2" = --root ] && [ -d "$3" ] || {
 echo 'usage: installed-helper.sh mavergreen-version|mavergreen-list --root VOLUME' >&2;exit 2;
}
case "$1" in
 mavergreen-version)command_name=version;;
 mavergreen-list)command_name=list;;
 *)echo 'installed-helper: unknown operation' >&2;exit 2;;
esac
volume=$(CDPATH='' cd "$3" && pwd -P) || exit 2
helper=${volume%/}/usr/local/bin/mavergreen
[ -f "$helper" ] && [ -x "$helper" ] && [ ! -L "$helper" ] || {
 echo "installed-helper: cannot find the installed helper at $helper" >&2;exit 2;
}
exec /bin/sh "$helper" --root "$volume" "$command_name"
