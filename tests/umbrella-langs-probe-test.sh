#!/bin/sh
# platform: host-agnostic
# spec: .superpowers/QUEUE.md 306 -- umbrella-langs names a compiler that cannot target arm64 as
#       such, before its multi-arch case could blame include(Mavericks) for it.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/umbrella-langs-probe-test.XXXXXX")"; trap 'rm -rf "$work"' EXIT
fail() { echo "FAIL: umbrella-langs-probe-test: $*"; exit 1; }

printf '#!/bin/sh\nfor a do [ "$a" != arm64 ] || exit 1; done\nexit 0\n' > "$work/noarm-cc"
printf '#!/bin/sh\nexit 0\n' > "$work/cc"
printf '#!/bin/sh\nexit 1\n' > "$work/cmake"
chmod +x "$work/noarm-cc" "$work/cc" "$work/cmake"

rc=0; out="$(UMBRELLA_LANGS_CC="$work/noarm-cc" CMAKE="$work/cmake" sh "$here/umbrella-langs.sh" 2>&1)" || rc=$?
[ "$rc" -eq 1 ] || fail "a compiler with no arm64: exit $rc, want 1: $out"
case "$out" in *"this compiler ($work/noarm-cc) cannot target arm64"*) ;; *) fail "no 'cannot target arm64' line: $out" ;; esac
case "$out" in *clobbered*|*"must not touch"*) fail "it blamed the umbrella: $out" ;; esac

rc=0; out="$(UMBRELLA_LANGS_CC="$work/cc" CMAKE="$work/cmake" sh "$here/umbrella-langs.sh" 2>&1)" || rc=$?
case "$out" in *"cannot target arm64"*) fail "a compiler that targets arm64 failed the probe: $out" ;; esac
case "$out" in *"universally includable"*) ;; *) fail "past the probe it did not reach the configure cases: $out" ;; esac
echo "PASS: umbrella-langs-probe-test"
