#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/legacy-grandfather-burndown.md -- an unchanged-size table cannot introduce or restore grandfathering.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-grandfather-burndown.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
anchor=1d94a834357dcc53857b40a45eaf7ea5b93dd2b3
git init -q "$r"
git -C "$r" config user.name 'Policy fixture'
git -C "$r" config user.email 'policy@example.invalid'
git -C "$r" fetch --quiet --depth 1 --no-tags "$here" "$anchor"
git -C "$r" checkout -q -b baseline FETCH_HEAD
file=scripts/conventions-grandfathered
cp "$r/$file" "$w/baseline"
awk 'NR>1' "$w/baseline" > "$w/reduced"
run() {
 want=$1;detail=$2
 rm -f "$w/source"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
 sh "$here/scripts/policy/rules/grandfather-burndown.sh" legacy-grandfather-burndown --root "$r" --snapshot "$w/source" --kind product > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$want" -v detail="$detail" '
  $1=="result" && $2=="legacy-grandfather-burndown" && $3==want && index($5,detail) {found++}
  END{exit found!=1}
 ' "$w/report" || { printf 'FAIL: grandfathering needs %s and %s\n' "$want" "$detail";cat "$w/report";exit 1; }
}
run pass 'only retires'
{ cat "$w/reduced";printf 'packager future-port build/package.sh\n'; } | LC_ALL=C sort > "$r/$file"
run fail 'introduces or restores'
cp "$w/reduced" "$r/$file"
printf 'cxxabi fixture relative-path\n' >> "$r/$file"
run fail 'record grammar'
cp "$w/reduced" "$r/$file"
run pass 'only retires'
git -C "$r" commit -qam 'Retire one exception'
cp "$w/baseline" "$r/$file"
run fail 'introduces or restores'
cp "$w/reduced" "$r/$file"
git -C "$r" checkout -qb restoration
cp "$w/baseline" "$r/$file"
git -C "$r" commit -qam 'Restore the retired exception'
git -C "$r" checkout -q baseline
git -C "$r" merge -q --no-ff --no-edit restoration
cp "$w/reduced" "$r/$file"
git -C "$r" commit -qam 'Remove it again'
run fail 'introduces or restores'
original=$r
r=$w/shallow
git clone -q --depth 1 "file://$original" "$r"
run blocked 'first-parent'
printf 'PASS: policy-grandfather-burndown\n'
