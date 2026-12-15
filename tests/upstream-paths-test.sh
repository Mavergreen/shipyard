#!/bin/sh
# platform: host-agnostic
#   usage: upstream-paths-test.sh
#          scripts/upstream-paths, checked by product-name.sh check: the committed registry is valid;
#          one <registered short name> <absolute path> per line, sorted, each path once, with no . or
#          .. component, no wildcard, nothing under /usr/local/mavergreen and no build-machine path.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/product-name.sh"
fail() { echo "FAIL: upstream-paths: $1"; exit 1; }
w="$(mktemp -d "${TMPDIR:-/tmp}/upstream-paths.XXXXXX")"; trap 'rm -rf "$w"' EXIT

sh "$S" check || fail "the committed registry must be valid"
for p in /Library/Filesystems/macfuse.fs /usr/local/lib/libfuse.2.dylib /usr/local/lib/libfuse3.4.dylib; do
  grep -qx "macfuse $p" "$here/../scripts/upstream-paths" || fail "macfuse publishes $p, which its pkg makes real"
done

up() {  # $1 = expected exit (0 or 1), $2 = label, $3 = phrase (or -), then each line
  _want="$1"; _l="$2"; _ph="$3"; shift 3
  printf '%s\n' "$@" > "$w/up"
  rc=0; MAVERGREEN_UPSTREAM_PATHS="$w/up" sh "$S" check > "$w/out" 2>&1 || rc=$?
  [ "$rc" -eq "$_want" ] || fail "$_l: exit $rc, want $_want: $(cat "$w/out")"
  [ "$_ph" = - ] || grep -q -- "$_ph" "$w/out" || fail "$_l: should say '$_ph': $(cat "$w/out")"
}
up 0 "comments, blank lines and sorted lines" - '# a comment' '' 'linuxfs /usr/local/lib/liblkl.dylib' 'macfuse /Library/Filesystems/macfuse.fs' 'macfuse /usr/local/lib/libfuse.2.dylib'
up 1 "an unsorted registry" "not sorted" 'macfuse /usr/local/lib/libfuse.2.dylib' 'macfuse /Library/Filesystems/macfuse.fs'
up 1 "a repeated line" "duplicate path: /usr/local/lib/libfuse.2.dylib" 'macfuse /usr/local/lib/libfuse.2.dylib' 'macfuse /usr/local/lib/libfuse.2.dylib'
up 1 "one path under two products" "duplicate path: /usr/local/lib/libfuse.2.dylib" 'linuxfs /usr/local/lib/libfuse.2.dylib' 'macfuse /usr/local/lib/libfuse.2.dylib'
up 1 "an unregistered product" "not a registered product: no-such-product" 'no-such-product /usr/local/lib/libx.dylib'
up 1 "a line with no path" "not <name> <absolute path>" 'macfuse'
up 1 "a line with a third field" "not <name> <absolute path>" 'macfuse /usr/local/lib/libx.dylib extra'
for p in usr/local/lib/libx.dylib / /usr/local/lib/ /usr//local/lib /usr/local/../lib/libx.dylib /usr/local/./lib/libx.dylib /usr/local/lib/..; do
  up 1 "the path '$p'" "not an absolute path without . or .. components" "macfuse $p"
done
for p in '/usr/local/lib/libfuse*.dylib' '/usr/local/lib/libfuse?.dylib' '/usr/local/lib/libfuse[23].dylib'; do
  up 1 "the wildcard path $p" "a wildcard in" "macfuse $p"
done
up 1 "the family's own tree" "under /usr/local/mavergreen, the family's own tree" 'macfuse /usr/local/mavergreen/macfuse/lib/libfuse.2.dylib'
up 1 "the family's own tree itself" "under /usr/local/mavergreen, the family's own tree" 'macfuse /usr/local/mavergreen'
for b in /home/runner /Users/runner /private/var/folders /var/folders /tmp /private/tmp /var/tmp; do
  up 1 "a build-machine path under $b" "is under $b, a build-machine path" "macfuse $b/x/libfuse.dylib"
done
rc=0; MAVERGREEN_UPSTREAM_PATHS="$w/absent" sh "$S" check > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 2 ] && grep -q "cannot read the upstream paths" "$w/out" || fail "a missing registry: exit $rc, want 2: $(cat "$w/out")"
echo "PASS: upstream-paths"
