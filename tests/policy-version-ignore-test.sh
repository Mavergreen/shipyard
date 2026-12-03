#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/version-output-ignored.md -- root VERSION is an explicitly and effectively ignored build product, independent of ambient Git excludes or tracked membership.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/version-ignore.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
printf '1.2\n' > "$r/UPSTREAM_VERSION";git -C "$r" add UPSTREAM_VERSION
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: version ignore exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
}
verdict() {
 awk -F '\t' -v want="$1" '$1=="result" && $2=="version-output-ignored" {n++;actual=$3} END{exit n!=1 || actual!=want}' "$w/report" || { echo "FAIL: missing version-output-ignored $1 verdict";cat "$w/report";exit 1; }
}
base='.superpowers/
.idea/
ignored-work/'
printf '%s\n' "$base" > "$r/.gitignore";git -C "$r" add .gitignore
run 1;verdict fail
printf '/VERSION\n' >> "$r/.git/info/exclude"
run 1;verdict fail
printf '/VERSION\n' > "$w/global-excludes"
git -C "$r" config core.excludesFile "$w/global-excludes"
run 1;verdict fail
for pattern in /VERSION VERSION;do
 printf '%s\n%s\n' "$base" "$pattern" > "$r/.gitignore";git -C "$r" add .gitignore
 run 0;verdict pass
done
for pattern in '*' '/VERSION/' '/VERSION
!/VERSION';do
 printf '%s\n%s\n' "$base" "$pattern" > "$r/.gitignore";git -C "$r" add -f .gitignore
 run 1;verdict fail
done
printf '%s\n/VERSION\n' "$base" > "$r/.gitignore";git -C "$r" add -f .gitignore
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export";verdict pass
printf '1.2\n' > "$r/VERSION";git -C "$r" add -f VERSION
run 1;verdict pass
grep -q 'version-untracked.fail' "$w/report" || { echo 'FAIL: tracked VERSION obligation lost';exit 1; }
git -C "$r" rm -q --cached VERSION;rm "$r/VERSION"
run 0 --kind non-product;verdict not-applicable
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
rule() {
 sh "$here/scripts/policy/rules/checkout.sh" version-output-ignored --root "$r" --snapshot "$w/snapshot" --kind "${2:-product}" > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 verdict "$1"
}
printf '%s\n' "$base" > "$r/.gitignore"
rule blocked
printf '%s\n/VERSION\n' "$base" > "$r/.gitignore"
rule pass
rule blocked auto
mv "$r/.gitignore" "$w/outside-ignore"
ln -s "$w/outside-ignore" "$r/.gitignore"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/symlink-snapshot"
mv "$w/symlink-snapshot" "$w/snapshot"
rule blocked
rm "$r/.gitignore";mv "$w/outside-ignore" "$r/.gitignore"
git -C "$r" rm -q --cached .gitignore
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/candidate-snapshot"
mv "$w/candidate-snapshot" "$w/snapshot"
rule blocked
rm "$r/.gitignore"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/missing-snapshot"
mv "$w/missing-snapshot" "$w/snapshot"
rule fail
printf 'PASS: policy-version-ignore\n'
