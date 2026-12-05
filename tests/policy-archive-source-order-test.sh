#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/archive-recipe.sh -- verify one required workflow calls a rooted archive-first recipe with matching dependencies and outputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-archive-source-order.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/product
mkdir -p "$repo/.github/workflows" "$repo/packaging" "$repo/build"
cp "$here/scripts/templates/msc.sh" "$repo/build/msc.sh"
cat > "$w/workflow" <<'YAML'
name: Archive fixture
on: [push]
jobs:
  version-check:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.version.outputs.version }}
    steps:
      - id: version
        run: echo version=1.0 >> "$GITHUB_OUTPUT"
  build:
    needs: version-check
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: |
          set -eu
          pkg="$(sh packaging/build-pkg.sh "$APP" "$PREFIX" "${{ needs.version-check.outputs.version }}" dist)"
          [ -f "$pkg" ] || exit 1
      - uses: actions/upload-artifact@v7
        with:
          name: product
          if-no-files-found: error
          path: |
            dist/*.pkg
            dist/*-macos-*.tar.gz
  publish:
    needs: [build, version-check]
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      artifact: product
      product: widget
      version: ${{ needs.version-check.outputs.version }}
YAML
cat > "$w/recipe" <<'RECIPE'
#!/bin/sh
# platform: host-agnostic
# spec: policy-archive-source-order-test.sh -- model the freetype family recipe's archive, staging and package outputs.
set -eu
app=$1 prefix=$2 version=$3 out=$4
repo=$(cd "$(dirname "$0")/.." && pwd)
. "$repo/build/msc.sh"
work=$(mktemp -d "$out/.widget-pkg.XXXXXX")
archive="widget-$version-macos-x86_64.tar.gz"
sh "$SHIPYARD/stage_standalone.sh" "$work/stage" widget "$version" x86_64 "$work/$archive" >&2
set -- --requires 'clang22>=22.1'
sh "$SHIPYARD/stage_pkg_from_archive.sh" "$@" --repo "$repo" "$work/$archive" "$repo/packaging/widget.standalone-bundled" "$work/root" >&2
sh "$SHIPYARD/stage_product.sh" --stage "$work/root" "$@" --product widget --name Widget --version "$version" --scripts-out "$work/scripts" --updater-app "$app" >&2
sh "$SHIPYARD/build_component_pkg.sh" --root "$work/root" --identifier dev.mavergreen.widget --version "$version" --install-location / --scripts "$work/scripts" --out "$work/component.pkg" >&2
pkg="widget-$version.pkg"
sh "$SHIPYARD/set_install_floor.sh" --identifier dev.mavergreen.widget --title Widget --component "$work/component.pkg" --out "$work/$pkg" --require-scripts --host-arch x86_64 >&2
mv "$work/$archive" "$out/$archive"
mv "$work/$pkg" "$out/$pkg"
printf '%s\n' "$out/$pkg"
RECIPE
printf 'clang22 deps/clang22\n' > "$repo/packaging/widget.standalone-bundled"
workflow=$repo/.github/workflows/release.yml
recipe=$repo/packaging/build-pkg.sh
cp "$w/workflow" "$workflow"
cp "$w/recipe" "$recipe"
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
