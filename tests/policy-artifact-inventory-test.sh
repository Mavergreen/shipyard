#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-inventory.sh -- every source-planned artifact must exist, and unplanned, substituted or altered subjects cannot reuse an earlier inventory.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-inventory.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/context" --out "$w/plan"
mkdir "$w/dist"
pkg=$w/dist/widget-1.2-mavericks.1.pkg;program=$w/dist/widget-1.2-mavericks.1
printf 'package bytes\n' > "$pkg";printf 'program bytes\n' > "$program"
run() {
 name=$1;expected=$2;prior=${3-}
 set -- sh "$here/scripts/policy/artifact-inventory.sh" --root "$r" --plan "$w/plan" --dist "$w/dist" --out "$w/$name.inventory"
 [ -z "$prior" ] || set -- "$@" --expected "$prior"
 rc=0;"$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name artifact inventory returned $rc expected $expected";cat "$w/error";exit 1; }
 [ "$expected" = 0 ] || [ ! -e "$w/$name.inventory" ] || { echo 'FAIL: incomplete artifact inventory published';exit 1; }
}
run measured 0
run repeated 0 "$w/measured.inventory"
awk -F '\t' '$1=="artifact" {n++;if(length($7)!=64)bad=1} END{exit bad || n!=2}' "$w/measured.inventory" || { echo 'FAIL: measured artifacts omitted bound file bytes';exit 1; }
rm "$program";run omitted-program 2
printf 'program bytes\n' > "$program";printf 'unexpected\n' > "$w/dist/unplanned"
run extra-output 2
rm "$w/dist/unplanned";mv "$program" "$w/outside";ln -s "$w/outside" "$program"
run substituted-program 2
rm "$program";mv "$w/outside" "$program"
printf 'different program bytes\n' > "$program";run stale-proof 2 "$w/measured.inventory";run changed 0
cmp -s "$w/measured.inventory" "$w/changed.inventory" && { echo 'FAIL: different artifact bytes retained same inventory';exit 1; }
chmod u+x "$program";run stale-mode-proof 2 "$w/changed.inventory";run changed-mode 0
cmp -s "$w/changed.inventory" "$w/changed-mode.inventory" && { echo 'FAIL: changed artifact mode retained old inventory';exit 1; }
mkfifo "$w/dist/unmeasurable";run special-output 2;rm "$w/dist/unmeasurable"
rm "$pkg" "$program";run empty 2
printf 'PASS: policy-artifact-inventory\n'
