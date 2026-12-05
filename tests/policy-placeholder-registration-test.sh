#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/placeholder-registered.md -- the exact authored placeholder bytes must be present in the shared registry revision.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-placeholder-registration.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/repo
mkdir "$r"
g() { git -C "$r" -c user.name=Fixture -c user.email=fixture@example.invalid "$@"; }
g init -q
mkdir "$r/scripts"
printf '# known placeholder hashes\n' > "$r/scripts/placeholder-icons.sha256"
g add -A;g commit -qm base
base=$(g rev-parse HEAD)
icon='App Icon.icns'
printf 'icns\000\000\000\010' > "$r/$icon"
g add -A;g commit -qm 'Add placeholder image'
unregistered=$(g rev-parse HEAD)
run() {
 expected=$1;shift;code=0
 sh "$SELF/scripts/policy/placeholder-registration.sh" "$r" "$base" "$@" > "$w/report" 2> "$w/error" || code=$?
 [ "$code" = "$expected" ] || { cat "$w/report" "$w/error";printf 'expected %s, got %s\n' "$expected" "$code" >&2;exit 1; }
 if [ "$expected" = 2 ];then [ ! -s "$w/report" ];else sh "$SELF/scripts/policy/format.sh" validate "$w/report";fi
}
run 1 "$unregistered" "$icon"
digest=$(shasum -a 256 < "$r/$icon" | awk '{print $1}')
printf '%s  # fixture placeholder\n' "$digest" >> "$r/scripts/placeholder-icons.sha256"
g add -A;g commit -qm 'Register the same placeholder'
registered=$(g rev-parse HEAD)
run 0 "$registered" "$icon"
grep -q 'result[[:space:]]placeholder-registered[[:space:]]pass' "$w/report"
run 0 "$unregistered" "$icon" "$r" "$registered"
run 2 "$registered" '../unrelated.icns'
rm "$r/$icon";ln -s scripts/placeholder-icons.sha256 "$r/$icon"
g add -A;g commit -qm 'Substitute a symlink'
run 2 HEAD "$icon"
run 2 missing-ref "$icon"
printf 'PASS: policy-placeholder-registration\n'
