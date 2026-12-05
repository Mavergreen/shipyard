#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/archive-recipe.sh -- verify one required workflow calls a rooted archive-first recipe with matching dependencies and outputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-archive-source-order.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/product
. "$here/tests/lib/policy_archive_recipe_fixture.sh"
policy_archive_recipe_fixture "$repo" widget "$here"
printf 'clang22 deps/clang22\n' > "$repo/packaging/widget.standalone-bundled"
workflow=$repo/.github/workflows/release.yml
recipe=$repo/packaging/build-pkg.sh
cp "$workflow" "$w/workflow"
cp "$recipe" "$w/recipe"
git -C "$repo" init -q
git -C "$repo" add .github packaging build
check() {
  git -C "$repo" add .github packaging build
  rc=0
  sh "$here/scripts/policy/workflow/archive-recipe.sh" "$repo" "$w/report" > "$w/out" 2> "$w/error" || rc=$?
  if [ "$rc" -ne "$1" ]; then
    cat "$w/out" "$w/error" "$w/report" >&2
    printf 'FAIL: source archive recipe exit %s, want %s\n' "$rc" "$1" >&2
    exit 1
  fi
  awk -F '\t' -v state="$2" '$1=="result" && $2=="archive-primary" && $3==state {seen++} END {exit seen!=1}' "$w/report"
  rm -f "$w/report"
}
check 0 pass
sed '/stage_pkg_from_archive/s@\$work/\$archive@\$work/other.tar.gz@' "$w/recipe" > "$recipe"
check 1 fail
sed '/stage_product\.sh/s/"\$@"/--requires zig/' "$w/recipe" > "$recipe"
check 1 fail
sed '/build_component_pkg\.sh/s@\$work/root@\$work/other@' "$w/recipe" > "$recipe"
check 1 fail
awk '/^sh .*stage_pkg_from_archive/ { print "if false; then"; print; print "fi"; next } {print}' "$w/recipe" > "$recipe"
check 2 blocked
cp "$w/recipe" "$recipe"
sed 's/dist\/\*-macos-\*.tar.gz/dist\/other.txt/' "$w/workflow" > "$workflow"
check 1 fail
sed 's/needs: \[build, version-check\]/needs: version-check/' "$w/workflow" > "$workflow"
check 1 fail
sed '/^  publish:$/a\
    if: always()
' "$w/workflow" > "$workflow"
check 2 blocked
printf 'PASS: policy-archive-source-order\n'
