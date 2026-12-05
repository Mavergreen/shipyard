#!/bin/sh
# platform: host-agnostic
# spec: scripts/artifact-facts.sh -- installed preset configs require an authored recurring icon workflow even when the caller workflow goes missing.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-preset-source.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.2-mavericks.1
package=sdl3-$version.pkg
conf=widget.conf
repo=$w/repo
product_dir=$w/root/usr/local/mavergreen/sdl3
preset_dir=$product_dir/share/porthole/presets
export GITHUB_REPOSITORY=Mavergreen/sdl3 SOURCE_DATE_EPOCH=1700000000
mkdir -p "$repo/.github/workflows" "$preset_dir" "$w/dist"
git -C "$repo" init -q
cat > "$repo/$conf" <<'CONF'
APT_REPO='deb https://vendor.invalid/apt stable main'
APT_KEY_URL=https://vendor.invalid/key.gpg
APT_PKGS=widget
ICON_URL=https://vendor.invalid/icon.png
ICON_GLOB=/usr/share/icons/widget.png
CONF
cat > "$repo/.github/workflows/icons.yml" <<'YAML'
on:
  push:
  schedule:
    - cron: '17 9 * * 1'
jobs:
  preset:
    uses: Mavergreen/shipyard/.github/workflows/preset-icons.yml@v1
    with:
      conf: widget.conf
YAML
printf '## Conformance deviations\n\n- no-standalone:sdl3: This fixture exercises installer integration alone.\n' > "$repo/INGREDIENTS.md"
commit() {
  git -C "$repo" add -A
  git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm fixture
}
commit
cp "$repo/$conf" "$preset_dir/$conf"
printf 'APP_VERSION=%s\n' "$version" >> "$preset_dir/$conf"
fail() { printf 'FAIL: %s\n' "$*" >&2;cat "$w/log" >&2;exit 1; }
sh "$here/scripts/stage_product.sh" --stage "$w/root" --product sdl3 --name SDL3 --version "$version" \
  --requires porthole --scripts-out "$w/scripts" > "$w/log" 2>&1 || fail 'stage the preset package'
sh "$here/scripts/build_component_pkg.sh" --root "$w/root" --identifier dev.mavergreen.sdl3 --version "$version" \
  --install-location / --scripts "$w/scripts" --out "$w/component.pkg" > "$w/log" 2>&1 || fail 'build its component'
sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --base-version 1.0.0 \
  --component "$w/component.pkg" --out "$w/dist/$package" > "$w/log" 2>&1 || fail 'build its distribution'
observe() {
  want=$1;verdict=$2;status=0
  sh "$here/scripts/artifact-facts.sh" "$w/dist" "$version" "$repo" > "$w/facts" 2> "$w/log" || fail 'collect package facts'
  sh "$here/scripts/check-artifact-conformance.sh" < "$w/facts" > "$w/log" 2>&1 || status=$?
  [ "$status" = "$want" ] || fail "unexpected $verdict conformance exit $status"
  grep -q "^preset-icon-source $package usr/local/mavergreen/sdl3/share/porthole/presets/$conf $verdict " "$w/facts" || fail "missing $verdict preset source evidence"
}
observe 0 pass
printf 'artifact\tmain\tpackage\t%s\tx86_64\t644\t-\n' "$package" > "$w/inventory"
coverage=$here/scripts/policy/artifact-fact-coverage.awk
awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/facts" || fail 'complete package evidence cannot be read'
awk '$1!="preset-icon-source" {print}' "$w/facts" > "$w/omitted"
if awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/omitted";then fail 'missing installed preset source evidence was accepted';fi
rm "$repo/.github/workflows/icons.yml"
commit
observe 1 fail
grep -Fq 'shared preset icon workflow' "$w/log" || fail 'missing recurring workflow is reported at package time'
printf 'PASS: policy-artifact-preset-source\n'
