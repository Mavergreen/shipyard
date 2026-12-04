#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/git-read.sh -- derive one literal GitHub repository from local origin metadata without transports, config writes or credential disclosure.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
scripts=$(CDPATH='' cd "$scripts" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/git-repository.XXXXXX");trap 'rm -rf "$w"' EXIT
git init -q "$w/repo";r=$w/repo
reader=$scripts/policy/git-read.sh
for origin in https://github.com/Mavergreen/demo.git git@github.com:Mavergreen/demo.git ssh://git@github.com/Mavergreen/demo.git https://github.com/Mavergreen/demo;do
 git -C "$r" config --local --replace-all remote.origin.url "$origin"
 rc=0;sh "$reader" "$r" github-repository > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 0 ] && [ "$(cat "$w/out")" = Mavergreen/demo ] || { echo "FAIL: literal GitHub origin query returned $rc expected repository";cat "$w/error";exit 1; }
done
for origin in https://github.com/Mavergreen/.github.git git@github.com:Mavergreen/.github.git ssh://git@github.com/Mavergreen/.github.git;do
 git -C "$r" config --local --replace-all remote.origin.url "$origin"
 rc=0;sh "$reader" "$r" github-repository > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 0 ] && [ "$(cat "$w/out")" = Mavergreen/.github ] || { echo "FAIL: literal profile repository origin returned $rc expected Mavergreen/.github";cat "$w/error";exit 1; }
done
for origin in https://credential-canary@github.com/Mavergreen/demo.git https://example.invalid/Mavergreen/demo.git https://github.com/Mavergreen/demo.git?token=credential-canary file:///private/tmp/repository git@alias:Mavergreen/demo.git https://github.com/../demo;do
 git -C "$r" config --local --replace-all remote.origin.url "$origin"
 rc=0;sh "$reader" "$r" github-repository > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo 'FAIL: unsupported origin became repository identity';exit 1; }
 if grep -q credential-canary "$w/out" "$w/error";then echo 'FAIL: origin credential value was disclosed';exit 1;fi
done
git -C "$r" config --local --replace-all remote.origin.url https://github.com/Mavergreen/demo.git
git -C "$r" config --local --add remote.origin.url https://github.com/Mavergreen/other.git
rc=0;sh "$reader" "$r" github-repository > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo 'FAIL: ambiguous origin selection accepted';exit 1; }
git -C "$r" config --local --unset-all remote.origin.url
rc=0;sh "$reader" "$r" github-repository > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/out" ] || { echo 'FAIL: absent origin did not remain unavailable';exit 1; }
git -C "$r" config --local remote.origin.url https://github.com/Mavergreen/demo.git
rc=0;sh "$reader" "$r" github-repository --unset-all remote.origin.url > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ "$(git -C "$r" config --local --get remote.origin.url)" = https://github.com/Mavergreen/demo.git ] || { echo 'FAIL: read-only origin verb accepted writer arguments';exit 1; }
printf 'PASS: policy-git-repository\n'
