#!/bin/sh
# platform: host-agnostic
# usage: final-replay-readers.sh > ENV
# spec: tests/policy-publisher-assets-test.sh -- only the opt-in route provisions readers before its upload gate.
set -eu
self=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
fail() { printf 'final-replay-readers: %s\n' "$1" >&2; exit 2; }
case "${HOME:-}" in /*) ;; *) fail 'a stable absolute HOME is required';; esac
pin=$self/../components/clang22
case "$(uname -s)" in
 Linux)
    cache=$HOME/.cache/mavergreen-clang22
    version=$(tr -d ' \t\n' < "$pin/version")
    case "$version" in ''|.|..|*[!A-Za-z0-9._-]*) fail 'invalid trusted clang22 version';; esac
    prefix=$(MAVERGREEN_CLANG22_CACHE="$cache" CLANG22_INSTALLED="$cache/$version/linux" CLANG22_HOST=linux \
      sh "$self/fetch_clang22.sh" "$pin") || fail 'the pinned Linux Mach-O readers could not be provided'
    ;;
 Darwin)
    prefix=$(sh "$self/fetch_clang22.sh" "$pin") || fail 'the pinned Darwin Mach-O readers could not be provided'
    ;;
 *) fail 'unsupported artifact reader host';;
esac
case "$prefix" in /*) ;; *) fail 'the compiler provider did not return an absolute prefix';; esac
linebreak='
'
case "$prefix" in *"$linebreak"*|*"$(printf '\r')"*|*=*) fail 'the compiler provider returned an invalid environment value';; esac
for reader in lipo otool nm ar objdump strings; do
    [ -f "$prefix/bin/llvm-$reader" ] && [ -x "$prefix/bin/llvm-$reader" ] ||
      fail "the pinned llvm-$reader is unavailable"
done
for reader in python3 gzip cpio tar; do
    command -v "$reader" >/dev/null || fail "the host $reader reader is unavailable"
done
# spec: scripts/policy/artifact-observation.sh -- use the same scrubbed package-reader cache context.
env -i PATH="$PATH" LC_ALL=C HOME="$HOME" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
  sh "$self/fetch_stevedore.sh" >/dev/null || fail 'the pinned native package reader could not be provided'
printf '%s\n' "LIPO=$prefix/bin/llvm-lipo" "OTOOL=$prefix/bin/llvm-otool" "NM=$prefix/bin/llvm-nm" \
  "AR=$prefix/bin/llvm-ar" "OBJDUMP=$prefix/bin/llvm-objdump" "STRINGS=$prefix/bin/llvm-strings"
