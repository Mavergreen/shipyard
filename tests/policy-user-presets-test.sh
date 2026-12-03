#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/user-presets-private.md -- tracked shared presets protect the local override through effective source-owned ignore declarations.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/user-presets.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
printf '{}\n' > "$r/CMakePresets.json";git -C "$r" add CMakePresets.json
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: user presets exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
}
verdict() {
 awk -F '\t' -v want="$1" '$1=="result" && $2=="user-presets-private" {n++;actual=$3} END{exit n!=1 || actual!=want}' "$w/report" || { echo "FAIL: missing user-presets-private $1 verdict";exit 1; }
}
run 1;verdict fail
printf '/CMakeUserPresets.json\n' > "$r/.git/info/exclude"
run 1;verdict fail
printf '/CMakeUserPresets.json\n' > "$w/global-excludes";git -C "$r" config core.excludesFile "$w/global-excludes"
run 1;verdict fail
cp "$r/.gitignore" "$w/base"
for pattern in /CMakeUserPresets.json CMakeUserPresets.json 'CMakeUser*.json';do
 cat "$w/base" > "$r/.gitignore";printf '%s\n' "$pattern" >> "$r/.gitignore"
 run 0;verdict pass
done
for pattern in '/CMakeUserPresets.json/' '/CMakeUserPresets.json
!/CMakeUserPresets.json';do
 cat "$w/base" > "$r/.gitignore";printf '%s\n' "$pattern" >> "$r/.gitignore"
 run 1;verdict fail
done
cat "$w/base" > "$r/.gitignore";printf '/CMakeUserPresets.json\n' >> "$r/.gitignore"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export";verdict pass
printf '{}\n' > "$r/CMakeUserPresets.json";git -C "$r" add -f CMakeUserPresets.json
run 1;verdict fail
git -C "$r" rm -q --cached CMakeUserPresets.json;rm "$r/CMakeUserPresets.json"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
cat "$w/base" > "$r/.gitignore"
sh "$here/scripts/policy/rules/checkout.sh" user-presets-private --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
verdict blocked
cat "$w/base" > "$r/.gitignore";printf '/CMakeUserPresets.json\n' >> "$r/.gitignore"
printf '{"changed":true}\n' > "$r/CMakePresets.json"
sh "$here/scripts/policy/rules/checkout.sh" user-presets-private --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
verdict blocked
printf '{}\n' > "$r/CMakePresets.json"
mv "$r/.gitignore" "$w/outside-ignore";ln -s "$w/outside-ignore" "$r/.gitignore"
run 2;verdict blocked
rm "$r/.gitignore";mv "$w/outside-ignore" "$r/.gitignore"
git -C "$r" add .gitignore
git -C "$r" rm -q --cached .gitignore
# spec: scripts/policy/rules/checkout.sh -- The separate VERSION rule blocks on this candidate declaration.
run 2;verdict fail
git -C "$r" add .gitignore
cat "$w/base" > "$r/.gitignore";printf '/CMakeUserPresets.json\n' >> "$r/.gitignore"
git -C "$r" rm -q --cached CMakePresets.json
run 0;verdict not-applicable
printf 'PASS: policy-user-presets\n'
