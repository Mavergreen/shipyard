#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/retired-lines-dir.md -- root lines directories are retired layout; unrelated nested names remain valid.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/retired-lines.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: retired lines exit $rc want $want";cat "$w/report" "$w/error";exit 1; }
}
verdict() {
 awk -F '\t' -v want="$1" '$1=="result" && $2=="retired-lines-dir" {n++;actual=$3} END{exit n!=1 || actual!=want}' "$w/report" || { echo "FAIL: retired-lines-dir expected $1";cat "$w/report";exit 1; }
}
mkdir -p "$r/lines/126"
printf '1.26.1\n' > "$r/lines/126/UPSTREAM_VERSION";git -C "$r" add lines
run 1;verdict fail
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 1 --export-manifest "$w/export";verdict fail
git -C "$r" rm -r -q --cached lines
rm -rf "$r/lines";mkdir "$r/lines"
run 1;verdict fail
printf 'untracked\n' > "$r/lines/pin"
run 1;verdict fail
printf '/lines/\n' >> "$r/.gitignore"
run 1;verdict fail
rm -rf "$r/lines"
mkdir -p "$r/documentation/lines"
printf 'nested content\n' > "$r/documentation/lines/readme"
git -C "$r" add documentation
run 0;verdict pass
printf 'regular root file\n' > "$r/lines"
git -C "$r" add lines
run 0;verdict pass
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/bound-source"
printf 'changed\n' >> "$r/lines"
sh "$here/scripts/policy/rules/layout.sh" retired-lines-dir --root "$r" --snapshot "$w/bound-source" --kind product > "$w/report"
verdict blocked
git -C "$r" rm -q -f --cached lines;rm "$r/lines"
mkdir -p "$w/outside"
printf 'never read this target as source\n' > "$w/outside/file"
ln -s "$w/outside" "$r/lines";git -C "$r" add lines
run 2;verdict blocked
run 0 --kind non-product;verdict not-applicable
git -C "$r" rm -q -f --cached lines;rm "$r/lines"
ln -s missing-directory "$r/lines";git -C "$r" add lines
run 2;verdict blocked
git -C "$r" rm -q -f --cached lines;rm "$r/lines"
run 0;verdict pass
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/empty-source"
mkdir "$r/lines"
sh "$here/scripts/policy/rules/layout.sh" retired-lines-dir --root "$r" --snapshot "$w/empty-source" --kind product > "$w/report"
verdict fail
rmdir "$r/lines"
printf 'PASS: policy-retired-lines\n'
