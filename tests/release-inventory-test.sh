#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/release-inventory.sh -- expected release subjects come from the source-bound plan and declarations, never from the artifact producer's directory listing.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/release-inventory.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$here/tests/lib/release_fixture.sh"
release_fixture "$w";r=$w/product
make_plan() { sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/context" --out "$w/$1.plan"; }
run() {
 name=$1;expected=$2;make_plan "$name"
 rc=0;sh "$here/scripts/policy/release-inventory.sh" --root "$r" --plan "$w/$name.plan" --out "$w/$name.inventory" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name inventory returned $rc expected $expected";cat "$w/error";exit 1; }
 [ "$expected" = 0 ] || [ ! -e "$w/$name.inventory" ] || { echo 'FAIL: invalid inventory produced output';exit 1; }
}
run measured 0
awk -F '\t' '$1=="subject" {n++;if($2=="package" && $3=="package" && $4=="widget-1.2-mavericks.1.pkg" && $5=="x86_64")pkg=1} END{exit n!=2 || !pkg}' "$w/measured.inventory" || { echo 'FAIL: planned release inventory omitted or invented subjects';exit 1; }
printf 'changed\n' >> "$r/release-artifacts.tsv"
rc=0;sh "$here/scripts/policy/release-inventory.sh" --root "$r" --plan "$w/measured.plan" --out "$w/stale.inventory" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale.inventory" ] || { echo 'FAIL: changed declarations accepted under old release plan';exit 1; }
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
run missing-package 2
printf 'package\tpackage\t../outside.pkg\tx86_64\n' > "$r/release-artifacts.tsv"
run escaped-path 2
printf 'package\tpackage\twidget-{version}.pkg\tx86_64\nother\tdata\twidget-{version}.pkg\t-\n' > "$r/release-artifacts.tsv"
run duplicate-path 2
printf 'package\tpackage\twidget-{unknown}.pkg\tx86_64\n' > "$r/release-artifacts.tsv"
run unknown-template 2
: > "$r/release-artifacts.tsv"
run empty 2
printf 'PASS: release-inventory\n'
