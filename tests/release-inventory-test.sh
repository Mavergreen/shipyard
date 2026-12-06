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
# spec: scripts/release-artifact-plan.sh -- carry the checked release tuple and exact clean committed source without using the plan's publication prediction as authority.
git -C "$r" remote add origin https://github.com/Mavergreen/widget.git
producer_head=$(git -C "$r" rev-parse HEAD)
producer_tree=$(git -C "$r" rev-parse 'HEAD^{tree}')
same_tree_commit=$(printf 'Same bytes at another commit\n' | git -C "$r" -c user.name=fixture \
 -c user.email=fixture@example.invalid -c commit.gpgsign=false commit-tree "$producer_tree" -p "$producer_head")
[ "$same_tree_commit" != "$producer_head" ]
[ "$(git -C "$r" rev-parse "$same_tree_commit^{tree}")" = "$producer_tree" ]
producer_plan() {
 name=$1;expected=$2;target=$3;product=$4;repository=$5;version=$6;mode=$7;rc=0
 output=$w/$name.producer-plan
 PATH="${9:-$PATH}" sh "$here/scripts/release-artifact-plan.sh" --root "$r" --context "${8:-$w/context}" \
  --target "$target" --product "$product" --repository "$repository" --version "$version" --mode "$mode" \
  --out "$output" > "$w/producer-out" 2> "$w/producer-error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: producer $name returned $rc expected $expected";cat "$w/producer-error";exit 1; }
 if [ "$expected" = 0 ];then
  cmp "$w/measured.plan" "$output" || { echo 'FAIL: changed canonical producer plan';exit 1; }
 else
  [ ! -e "$output" ] && [ ! -s "$w/producer-out" ] || { echo 'FAIL: refused producer supplied output';exit 1; }
 fi
}
mkdir "$r/ignored-work"
printf 'generated scratch\n' > "$r/ignored-work/build-info.txt"
# spec: scripts/policy/test-evidence-library.sh -- ignored build output is admissible but cannot supply trusted host tools.
mkdir "$r/ignored-work/bin"
cat > "$r/ignored-work/bin/git" <<'SH'
#!/bin/sh
: > "${0%/*}/ran"
exit 91
SH
cp "$r/ignored-work/bin/git" "$r/ignored-work/bin/dirname"
chmod 755 "$r/ignored-work/bin/git" "$r/ignored-work/bin/dirname"
producer_plan checked-source 0 "$producer_head" widget Mavergreen/widget 1.2-mavericks.1 auto \
 "$w/context" "$r/ignored-work/bin:$PATH"
[ ! -e "$r/ignored-work/bin/ran" ]
mkdir "$w/existing.producer-plan"
printf 'keep this output\n' > "$w/existing.producer-plan/original"
rc=0
sh "$here/scripts/release-artifact-plan.sh" --root "$r" --context "$w/context" --target "$producer_head" \
 --product widget --repository Mavergreen/widget --version 1.2-mavericks.1 --mode auto \
 --out "$w/existing.producer-plan" > "$w/producer-out" 2> "$w/producer-error" || rc=$?
[ "$rc" -eq 2 ] && [ ! -s "$w/producer-out" ]
[ "$(find "$w/existing.producer-plan" -type f -print | wc -l | tr -d ' ')" -eq 1 ]
grep -qxF 'keep this output' "$w/existing.producer-plan/original"
producer_plan different-commit-same-bytes 2 "$same_tree_commit" widget Mavergreen/widget 1.2-mavericks.1 auto
grep -qF 'the caller checkout is not the exact release target' "$w/producer-error"
producer_plan wrong-product 2 "$producer_head" other Mavergreen/widget 1.2-mavericks.1 auto
grep -qF 'the release plan differs from the checked source, product, repository, tag or mode' "$w/producer-error"
producer_plan wrong-repository 2 "$producer_head" widget Mavergreen/other 1.2-mavericks.1 auto
grep -qF 'the caller checkout does not belong to the checked repository' "$w/producer-error"
producer_plan wrong-version 2 "$producer_head" widget Mavergreen/widget 1.2-mavericks.2 auto
grep -qF 'the release plan differs from the checked source, product, repository, tag or mode' "$w/producer-error"
producer_plan wrong-mode 2 "$producer_head" widget Mavergreen/widget 1.2-mavericks.1 local
grep -qF 'the release plan differs from the checked source, product, repository, tag or mode' "$w/producer-error"
producer_plan missing-context 2 "$producer_head" widget Mavergreen/widget 1.2-mavericks.1 auto "$w/unavailable-context"
grep -qF 'typed release context is unavailable' "$w/producer-error"
printf 'untracked input\n' > "$r/undeclared-input.txt"
producer_plan untracked-source 2 "$producer_head" widget Mavergreen/widget 1.2-mavericks.1 auto
grep -qF 'the release target checkout must be clean' "$w/producer-error"
rm "$r/undeclared-input.txt"
printf '1.3\n' > "$r/UPSTREAM_VERSION"
producer_plan tracked-change 2 "$producer_head" widget Mavergreen/widget 1.2-mavericks.1 auto
grep -qF 'the release target checkout must be clean' "$w/producer-error"
git -C "$r" update-index --assume-unchanged UPSTREAM_VERSION
[ -z "$(git -C "$r" status --porcelain)" ]
producer_plan hidden-tracked-change 2 "$producer_head" widget Mavergreen/widget 1.2-mavericks.1 auto
grep -qF 'the caller source bytes do not match the exact release target' "$w/producer-error"
git -C "$r" update-index --no-assume-unchanged UPSTREAM_VERSION
git -C "$r" checkout -- UPSTREAM_VERSION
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
# spec: scripts/release-artifact-plan.sh -- a clean checkout and plausible version cannot stand in for declared artifact intent.
git -C "$r" add release-artifacts.tsv
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm 'remove inventory'
missing_inventory_head=$(git -C "$r" rev-parse HEAD)
producer_plan missing-declaration 2 "$missing_inventory_head" widget Mavergreen/widget 1.2-mavericks.1 auto
grep -qF 'the declared before-sign inventory is unavailable' "$w/producer-error"
printf 'PASS: release-inventory\n'
