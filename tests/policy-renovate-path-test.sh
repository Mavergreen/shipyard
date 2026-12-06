#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/renovate-path.md -- only the canonical tracked Renovate config location is allowed; every alternative is accounted, even alongside canonical or an excused different path.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/renovate-path.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: renovate-path exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
}
verdict() {
 awk -F '\t' -v path="$1" -v want="$2" '$1=="result" && $2=="renovate-path" && $4==path {n++;actual=$3} END{exit n!=1 || actual!=want}' "$w/report" || { echo "FAIL: renovate-path $1 expected $2";cat "$w/report";exit 1; }
}
printf '{}\n' > "$r/renovate.json";git -C "$r" add renovate.json
run 1;verdict renovate.json fail
mkdir -p "$r/.github"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}' > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
run 1;verdict renovate.json fail;verdict .github/renovate.json pass
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/duplicate-export"
run 1 --export-manifest "$w/duplicate-export";verdict renovate.json fail
cp "$r/INGREDIENTS.md" "$w/ingredients"
printf '\n## Conformance deviations\n\n- renovate-path:renovate.json: fixture-specific alternate consumer; exit: move to canonical location\n' >> "$r/INGREDIENTS.md";git -C "$r" add INGREDIENTS.md
run 0;verdict renovate.json exempt-with-record
grep -q 'fixture-specific alternate consumer' "$w/report" || { echo 'FAIL: scoped exception reason not recorded';exit 1; }
printf '{}\n' > "$r/renovate.json5";git -C "$r" add renovate.json5
run 1;verdict renovate.json exempt-with-record;verdict renovate.json5 fail
git -C "$r" rm -q --cached renovate.json renovate.json5
rm "$r/renovate.json" "$r/renovate.json5"
cp "$w/ingredients" "$r/INGREDIENTS.md";git -C "$r" add INGREDIENTS.md
for path in renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5;do
 mkdir -p "$r/$(dirname "$path")";printf '{}\n' > "$r/$path";git -C "$r" add "$path"
 rm -f "$w/snapshot"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/renovate.sh" renovate-path --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 verdict "$path" fail
 git -C "$r" rm -q --cached "$path";rm "$r/$path"
done
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export";verdict .github/renovate.json pass
git -C "$r" rm -q --cached .github/renovate.json
printf '{}\n' > "$r/renovate.json"
run 0;verdict . not-applicable
git -C "$r" add .github/renovate.json renovate.json
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/bound-snapshot"
rule() {
 sh "$here/scripts/policy/rules/renovate.sh" renovate-path --root "$r" --snapshot "$w/bound-snapshot" --kind product > "$w/report" 2> "$w/rule-error"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 verdict "$1" "$2"
}
printf '\n' >> "$r/INGREDIENTS.md"
rule INGREDIENTS.md blocked
cp "$w/ingredients" "$r/INGREDIENTS.md"
rule renovate.json fail
rm "$r/renovate.json"
rc=0;sh "$here/scripts/policy/rules/renovate.sh" renovate-path --root "$r" --snapshot "$w/bound-snapshot" --kind product > "$w/report" 2> "$w/rule-error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/report" ] || { echo 'FAIL: unavailable source snapshot completed config inspection';exit 1; }
printf '{} \n' > "$r/renovate.json"
rule . blocked
printf '{}\n' > "$r/renovate.json"
printf '\n## Conformance deviations\n\n- renovate-path:renovate.json:\n' >> "$r/INGREDIENTS.md"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/malformed-snapshot"
mv "$w/malformed-snapshot" "$w/bound-snapshot"
rule INGREDIENTS.md blocked
cp "$w/ingredients" "$r/INGREDIENTS.md"
git -C "$r" rm -q --cached renovate.json;rm "$r/renovate.json"
mv "$r/.github/renovate.json" "$w/outside-config";ln -s "$w/outside-config" "$r/.github/renovate.json"
run 2;verdict .github/renovate.json blocked
# spec: scripts/check-family-conventions.sh -- the ordinary checkout without a
#       release workflow enforces the same tracked locations and scoped exceptions.
ordinary="$w/no-release"
policy_fixture "$ordinary"
git -C "$ordinary" rm -q -f --ignore-unmatch .github/workflows/release.yml
rm -f "$ordinary/.github/workflows/release.yml"
mkdir -p "$ordinary/.github"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}' > "$ordinary/.github/renovate.json"
git -C "$ordinary" add .github/renovate.json
for path in renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5; do
  mkdir -p "$ordinary/$(dirname "$path")"
  printf '{}\n' > "$ordinary/$path"
  (cd "$ordinary" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 ||
    { cat "$w/ordinary"; printf 'FAIL: ordinary non-product inspected untracked %s\n' "$path"; exit 1; }
  git -C "$ordinary" add "$path"
  rc=0
  (cd "$ordinary" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || rc=$?
  if [ "$rc" != 1 ] || ! grep -Fq "$path is a tracked Renovate config" "$w/ordinary"; then
    cat "$w/ordinary"; printf 'FAIL: ordinary non-product did not reject %s\n' "$path"; exit 1
  fi
  git -C "$ordinary" rm -q -f "$path"
done
printf '\n## Conformance deviations\n\n- renovate-path:renovate.json: fixture-specific alternate consumer; exit: move to canonical location\n' >> "$ordinary/INGREDIENTS.md"
printf '{}\n' > "$ordinary/renovate.json"
git -C "$ordinary" add renovate.json INGREDIENTS.md
(cd "$ordinary" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 ||
  { cat "$w/ordinary"; echo 'FAIL: ordinary non-product ignored the scoped deviation'; exit 1; }
mkdir -p "$ordinary/.gitlab"
printf '{}\n' > "$ordinary/.gitlab/renovate.json"
git -C "$ordinary" add .gitlab/renovate.json
rc=0
(cd "$ordinary" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || rc=$?
[ "$rc" = 1 ] && grep -Fq '.gitlab/renovate.json is a tracked Renovate config' "$w/ordinary" ||
  { cat "$w/ordinary"; echo 'FAIL: ordinary non-product extended a scoped deviation to a different location'; exit 1; }
if grep -q '^check-family-conventions: renovate.json is a tracked Renovate config' "$w/ordinary"; then
  cat "$w/ordinary"; echo 'FAIL: ordinary non-product rejected the excused location'; exit 1
fi
printf 'PASS: policy-renovate-path\n'
