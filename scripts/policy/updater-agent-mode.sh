#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-artifact-updater-agent-test.sh -- read the scheduled updater's actual executable and background arguments from the installed package.
set -eu
[ "$#" = 3 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/standalone-tree.sh"
volume=$1
agent=$2
updater=${3#/}
die() { printf 'updater-agent: %s\n' "$1" >&2;exit "$2"; }
shipyard_standalone_relative_path "$agent" && shipyard_standalone_relative_path "$updater" || exit 2
name=${updater##*/}
exec_path=$updater/Contents/MacOS/${name%.app}
info=$updater/Contents/Info.plist
reader=${STEVEDORE:-}
[ -n "$reader" ] || reader=$(sh "$SELF/fetch_stevedore.sh") || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-agent-mode.XXXXXX")
trap 'rm -rf "$w"' EXIT
safe_file() {
  shipyard_standalone_real_parents "$volume" "$1" && [ -f "$volume/$1" ] && [ ! -L "$volume/$1" ]
}
safe_file "$agent" || die 'the scheduled LaunchAgent is not an installed regular file' 1
safe_file "$exec_path" && [ -x "$volume/$exec_path" ] || die "the registered updater executable /$exec_path is unavailable" 1
safe_file "$info" || die 'the registered updater Info.plist is unavailable' 1
newline='
'
bundle_program=$("$reader" plist get "$volume/$info" CFBundleExecutable 2> "$w/error" && printf '.') ||
  die 'the registered updater has no readable CFBundleExecutable' 1
[ "$bundle_program" = "${exec_path##*/}$newline." ] || die 'the bundle executable differs from the scheduled updater' 1
# spec: tests/policy-artifact-updater-agent-test.sh -- numeric dictionary keys must not stand in for an ordered argument array.
"$reader" plist xml1 "$volume/$agent" > "$w/normalized" 2> "$w/error" || die 'the scheduled LaunchAgent is not a readable plist' 1
LC_ALL=C awk '
  $0=="\t<key>ProgramArguments</key>" {key++; next_type=1; next}
  next_type {next_type=0; if($0!="\t<array>")bad=1}
  END {exit key!=1 || bad || next_type}
' "$w/normalized" || die 'ProgramArguments must be an array' 1
field() {
  plist_status=0
  "$reader" plist get "$volume/$agent" "$1" > "$w/value" 2> "$w/error" || plist_status=$?
  case "$plist_status" in
    0) cat "$w/value";;
    1) case "$(cat "$w/error")" in *": $1: no such entry")return 1;;esac;return 2;;
    *)return 2;;
  esac
}
program_status=0
program=$(field Program && printf '.') || program_status=$?
case "$program_status" in
  0) [ "$program" = "/$exec_path$newline." ] || die 'Program overrides the registered updater executable' 1;;
  1);;
  *)die 'Program is not a readable executable path' 1;;
esac
argv0=$(field ProgramArguments:0 && printf '.') || die 'ProgramArguments does not name the updater executable' 1
[ "$argv0" = "/$exec_path$newline." ] || die 'ProgramArguments names a different executable' 1
mode=$(field ProgramArguments:1 && printf '.') || die 'ProgramArguments needs the scheduled --background flag' 1
[ "$mode" = "--background$newline." ] || die 'the daily LaunchAgent must use --background' 1
extra_status=0
field ProgramArguments:2 >/dev/null || extra_status=$?
[ "$extra_status" = 1 ] || die 'the daily LaunchAgent must carry only the background flag' 1
