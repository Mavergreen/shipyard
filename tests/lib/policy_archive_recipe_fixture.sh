# platform: host-agnostic
# spec: tests/policy-archive-source-order-test.sh, tests/stage-pkg-from-archive-test.sh -- share a source fixture with the same archive-first package shape.
policy_archive_recipe_fixture() (
  fixture_root=$1
  fixture_product=$2
  template_root=$3
  mkdir -p "$fixture_root/.github/workflows" "$fixture_root/packaging" "$fixture_root/build"
  cp "$template_root/scripts/templates/msc.sh" "$fixture_root/build/msc.sh"
  sed "s/widget/$fixture_product/g" > "$fixture_root/.github/workflows/release.yml" <<'YAML'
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
  sed "s/widget/$fixture_product/g" > "$fixture_root/packaging/build-pkg.sh" <<'RECIPE'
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
)
