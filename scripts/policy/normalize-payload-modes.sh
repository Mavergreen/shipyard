#!/bin/sh
# platform: host-agnostic
# spec: tests/build_component_pkg.bats -- normalize before writing and measure the completed modes.
set -eu
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo 'payload-modes: name one payload root' >&2; exit 2; }
CDPATH= cd -- "$1"
special_members() {
  find . ! -name . ! -type l \( -perm -4000 -o -perm -2000 \) -exec sh -c '
    for member do
      uid=0; gid=0
      [ ! -u "$member" ] || uid=1
      [ ! -g "$member" ] || gid=1
      printf "%s%s%s\000" "$uid" "$gid" "$member"
    done
  ' sh {} +
}
w="$(mktemp -d "${TMPDIR:-/tmp}/payload-modes.XXXXXX")"
trap 'rm -rf "$w"' EXIT
special_members > "$w/before" ||
  { echo 'payload-modes: cannot observe original setuid and setgid modes' >&2; exit 1; }
changed="$(find . ! -name . ! -type l \( -perm -020 -o -perm -002 \) -print -exec chmod go-w {} +)" ||
  { echo 'payload-modes: cannot normalize payload members' >&2; exit 1; }
chmod u=rwx,g=rx,o=rx,ug-s,a-t . || { echo 'payload-modes: cannot set the payload root to 0755' >&2; exit 1; }
remaining="$(find . ! -type l \( -perm -020 -o -perm -002 \) -print)" ||
  { echo 'payload-modes: cannot verify payload members' >&2; exit 1; }
root_mismatch="$(find . -prune ! -perm 0755 -print)" ||
  { echo 'payload-modes: cannot verify the payload root' >&2; exit 1; }
[ -z "$remaining" ] && [ -z "$root_mismatch" ] ||
  { echo 'payload-modes: normalized modes do not match the package contract' >&2; exit 1; }
special_members > "$w/after" ||
  { echo 'payload-modes: cannot observe normalized setuid and setgid modes' >&2; exit 1; }
cmp -s "$w/before" "$w/after" ||
  { echo 'payload-modes: normalization changed setuid or setgid modes' >&2; exit 1; }
if [ -n "$changed" ]; then
  printf '%s\n' "$changed" | awk 'END { print NR }'
else
  printf '0\n'
fi
