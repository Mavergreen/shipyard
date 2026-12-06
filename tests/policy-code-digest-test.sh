#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/code-digest.sh -- one location-independent code/data identity is shared by policy consumers.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
a=$(sh "$here/scripts/policy/code-digest.sh")
b=$(sh "$here/scripts/policy/remote.sh" version)
[ "$a" = "$b" ] && [ "${#a}" = 64 ] || { echo 'FAIL: policy consumers use different code identities';exit 1; }
printf '%s\n' "$a" | awk '/^[0-9a-f]+$/ {ok=1} END{exit !ok}'
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-code-dependencies.XXXXXX");trap 'rm -rf "$w"' EXIT
cp -R "$here/scripts" "$w/scripts"
cp "$here/default.json" "$w/default.json"
before=$(sh "$w/scripts/policy/code-digest.sh")
[ "$before" = "$a" ] || { echo 'FAIL: relocating the preset and scripts changed policy identity';exit 1; }
printf '\n' >> "$w/default.json"
after=$(sh "$w/scripts/policy/code-digest.sh")
[ "$before" != "$after" ] || { echo 'FAIL: changed preset bytes retained the policy identity';exit 1; }
bad=0
for helper in lib/vendored.sh lib/vendored-filter.awk lib/mach-interface.sh lib/mach-nm.sh check-shell-portability.sh mavericks_fetch.sh deviations.sh product-name.sh lib/product-registry.awk renovate-link.py policy/cmake-preset-root.cmake policy/sparkle-live-enclosure.py;do
 before=$(sh "$w/scripts/policy/code-digest.sh")
 cp "$w/scripts/$helper" "$w/helper"
 printf '\n' >> "$w/scripts/$helper"
 after=$(sh "$w/scripts/policy/code-digest.sh")
 if [ "$before" = "$after" ];then echo "FAIL: changing $helper did not invalidate policy identity";bad=1;fi
 cp "$w/helper" "$w/scripts/$helper"
done
cp "$w/scripts/lib/vendored.sh" "$w/external-helper"
rm "$w/scripts/lib/vendored.sh"
ln -s "$w/external-helper" "$w/scripts/lib/vendored.sh"
rc=0;sh "$w/scripts/policy/code-digest.sh" > "$w/out" 2> "$w/error" || rc=$?
if [ "$rc" != 2 ] || [ -s "$w/out" ];then echo 'FAIL: external symlink dependency was accepted';bad=1;fi
[ "$bad" = 0 ] || exit 1
printf 'PASS: policy-code-digest\n'
