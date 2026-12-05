#!/bin/sh
# platform: host-agnostic -- exercises boot-job interpretation with local command fixtures
# spec: scripts/policy/explain/uninstall-complete.md -- check the launchd result and continue later removals after a failure.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/uninstall-launchd.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/tools"
fail() { printf 'FAIL: %s\n' "$*" >&2; cat "$work/stdout" "$work/stderr" >&2;exit 1; }
TOOL_TRACE=$work/trace
export TOOL_TRACE
cat > "$work/tools/launchctl" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >> "$TOOL_TRACE"
case "$1" in
  unload)
    [ -z "$UNLOAD_MESSAGE" ] || printf '%s\n' "$UNLOAD_MESSAGE" >&2
    exit "$UNLOAD_STATUS" ;;
  list)
    case "$JOB_RESULT" in
      unavailable) printf 'launch_msg(): Socket is not connected\n' >&2;exit 1 ;;
      no_table) exit 0 ;;
      malformed) printf 'PID\tStatus\tLabel\nunknown\tunknown\tgarbled\n' ;;
      gone) printf 'PID\tStatus\tLabel\n0\t0\tdev.mavergreen.policy-fixture.other\n' ;;
      loaded) printf 'PID\tStatus\tLabel\n-\t0\tdev.mavergreen.policy-fixture\n' ;;
      *) exit 2 ;;
    esac ;;
  *) exit 2 ;;
esac
SH
cat > "$work/tools/sudo" <<'SH'
#!/bin/sh
[ "$1" = -u ] && [ "$2" = fixture ] && [ "$3" = launchctl ] || exit 2
printf '%s\n' "$*" >> "$TOOL_TRACE"
shift 2
exec "$@"
SH
cat > "$work/tools/stat" <<'SH'
#!/bin/sh
[ "$1" = -f ] && [ "$2" = %Su ] && [ "$3" = /dev/console ] || exit 2
[ "$CONSOLE_USER" != unavailable ] || exit 1
printf '%s\n' "$CONSOLE_USER"
SH
chmod +x "$work/tools/launchctl" "$work/tools/sudo" "$work/tools/stat"
ln -s "$(command -v awk)" "$work/tools/awk"

# spec: scripts/mavergreen.sh -- source only the cleanup functions so boot-mode probes cannot reach the filesystem removal dispatcher.
awk '
  /^unload\(\)/ {body=1}
  /^run_pre_uninstall_hook\(\)/ {exit}
  body {print}
' "$here/scripts/mavergreen.sh" > "$work/cleanup"
. "$work/cleanup"
console_daemon=Library/LaunchDaemons/dev.mavergreen.policy-fixture.plist
console_agent=Library/LaunchAgents/dev.mavergreen.policy-fixture.plist
pl_get() {
  case "$2" in
    Label) [ "$1" = "/$console_daemon" ] || [ "$1" = "/$console_agent" ] || return 2
      echo 'dev.mavergreen.policy-fixture' ;;
    outside:0) echo 'etc/first' ;;
    outside:1) echo 'etc/second' ;;
    *) return 1 ;;
  esac
}
manifest() { printf '%s\n' "$work/manifest"; }
: > "$work/manifest"
uninstall_path_types() { printf 'string\nstring\n'; }
run() {
  wanted=$1; job_path=$2; rc=0
  : > "$TOOL_TRACE"
  ( R=;PATH="$work/tools";export PATH;unload "$job_path" ) > "$work/stdout" 2> "$work/stderr" || rc=$?
  [ "$rc" -eq "$wanted" ] || fail "unload status $rc, expected $wanted for $JOB_RESULT"
}
export JOB_RESULT=loaded UNLOAD_STATUS=0 CONSOLE_USER=fixture UNLOAD_MESSAGE='launchctl: Error unloading: dev.mavergreen.policy-fixture'
run 1 "$console_daemon"
grep -Fq "$console_daemon" "$work/stderr" || fail 'a still-registered job needs a diagnostic'
grep -Fq "$UNLOAD_MESSAGE" "$work/stderr" || fail 'report the older launchctl diagnostic even when its status was zero'
JOB_RESULT=no_table
UNLOAD_MESSAGE=
run 1 "$console_daemon"
JOB_RESULT=malformed
run 1 "$console_daemon"
JOB_RESULT=unavailable
run 1 "$console_daemon"
grep -Fq 'Socket is not connected' "$work/stderr" || fail 'launchctl transport failure was discarded'
JOB_RESULT=gone
UNLOAD_STATUS=1
UNLOAD_MESSAGE='already absent'
run 0 "$console_daemon"
[ ! -s "$work/stderr" ] || fail 'a measured absent job needs no error'
UNLOAD_STATUS=0
UNLOAD_MESSAGE=
run 0 "$console_agent"
grep -Fxq -- "-u fixture launchctl unload -w /$console_agent" "$TOOL_TRACE" || fail 'agent unload changed its console user context'
grep -Fxq -- '-u fixture launchctl list' "$TOOL_TRACE" || fail 'agent postcondition changed its console user context'
CONSOLE_USER=root
run 0 "$console_agent"
[ ! -s "$TOOL_TRACE" ] || fail 'headless console must not issue GUI job commands'
CONSOLE_USER=unavailable
run 1 "$console_agent"
grep -Fq 'could not identify the console user' "$work/stderr" || fail 'a failed console lookup was mistaken for headless operation'
[ ! -s "$TOOL_TRACE" ] || fail 'an unavailable console must not issue GUI job commands'

R=$work/root
ROOT=$R
mkdir -p "$R/etc"
: > "$R/etc/first";: > "$R/etc/second"
unload() { [ "$1" != etc/first ]; }
rc=0
remove_listed fixture outside > "$work/stdout" 2> "$work/stderr" || rc=$?
[ "$rc" -eq 1 ] && [ ! -e "$R/etc/first" ] && [ ! -e "$R/etc/second" ] ||
  fail 'an unload failure must preserve removal of the same and later listed files'
printf 'PASS: policy-uninstall-launchd\n'
