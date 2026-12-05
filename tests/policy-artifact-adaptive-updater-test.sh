#!/bin/sh
# platform: host-agnostic -- measures real packaged Mach-O slices on native and cross compilers.
# spec: scripts/policy/explain/single-adaptive-artifact.md -- both native hosts receive one Shipyard updater.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
work=$(mktemp -d "${TMPDIR:-/tmp}/artifact-adaptive-updater.XXXXXX")
trap 'rm -rf "$work"' EXIT
export SOURCE_DATE_EPOCH=1700000000 GITHUB_REPOSITORY=Mavergreen/shipyard
version=1.0.3
package=mavericks-shipyard-$version.pkg
identifier=$(sh "$scripts/product-name.sh" identifier shipyard)
app=$(sh "$scripts/product-name.sh" updater-app shipyard)
bundle=$(sh "$scripts/product-name.sh" updater-bundle-id shipyard)
feed=$(sh "$scripts/product-name.sh" feed shipyard)
name=${app##*/}; bin=${name%.app}
source_app=$work/app/$name
payload=$work/root
CL=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
export NM=$CL/bin/llvm-nm LIPO=$CL/bin/llvm-lipo OTOOL=$CL/bin/llvm-otool STRINGS=$CL/bin/llvm-strings
mkdir -p "$source_app/Contents/MacOS" "$payload/usr/local/mavergreen/shipyard" "$work/repo" "$work/dist"
fail() { printf 'FAIL: %s\n' "$*" >&2; cat "$work/log" >&2;exit 1; }
fixture=$here/tests/lib/macho-executable-fixture.sh
sh "$fixture" "$CL" x86_64 10.9 0 "$work/x86_64" > "$work/log" 2>&1 || fail 'build x86_64 updater fixture'
sh "$fixture" "$CL" arm64 11.3 0 "$work/arm64" > "$work/log" 2>&1 || fail 'build arm64 updater fixture'
"$LIPO" -create "$work/x86_64" "$work/arm64" -output "$source_app/Contents/MacOS/$bin"
cp -p "$source_app/Contents/MacOS/$bin" "$work/universal"
cat > "$source_app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$bundle</string>
  <key>CFBundleExecutable</key><string>$bin</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>SUFeedURL</key><string>$feed</string>
</dict></plist>
PLIST
printf 'fixture\n' > "$payload/usr/local/mavergreen/shipyard/README"
printf '## Versioning\n\n- counter\n\n## Conformance deviations\n\n- no-standalone:shipyard: Test the single published package.\n' > "$work/repo/INGREDIENTS.md"
sh "$scripts/stage_product.sh" --stage "$payload" --product shipyard --name Shipyard --version "$version" \
  --scripts-out "$work/scripts" --updater-app "$source_app" > "$work/log" 2>&1 || fail 'stage the registered updater'
printf '# Shipyard for Mavericks\n\nFixture release.\n' > "$work/dist/RELEASE_NOTES.md"
installed="$payload/${app#/}"
repack() {
  rm -f "$work/component.pkg" "$work/dist/$package"
  sh "$scripts/build_component_pkg.sh" --root "$payload" --identifier "$identifier" --version "$version" --install-location / \
    --scripts "$work/scripts" --out "$work/component.pkg" > "$work/log" 2>&1 || fail 'pack the Shipyard component'
  sh "$scripts/set_install_floor.sh" --identifier "$identifier" --title Shipyard --base-version "$version" \
    --host-arch "$1" --component "$work/component.pkg" --out "$work/dist/$package" >> "$work/log" 2>&1 || fail 'pack its distribution'
  size=$(wc -c < "$work/dist/$package" | tr -d ' ')
  sh "$scripts/gen_appcast.sh" Shipyard "$version" "https://github.com/Mavergreen/shipyard/releases/download/v$version/$package" 10.9.5 \
    "$work/dist/RELEASE_NOTES.md" "sparkle:edSignature=\"x\" length=\"$size\"" > "$work/dist/shipyard.xml"
}
observe() {
  status=0
  sh "$scripts/artifact-facts.sh" "$work/dist" "$version" "$work/repo" > "$work/facts" 2> "$work/log" || fail 'read packed updater facts'
  rm -f "$work/report"
  sh "$scripts/check-artifact-conformance.sh" --identity-observations "$work/report" < "$work/facts" > "$work/log" 2>&1 || status=$?
  case "$1" in
    pass) [ "$status" -eq 0 ] && grep -Fxq "shipyard-updater-adaptive $package pass -" "$work/facts" || fail 'the same universal executable serves both hosts' ;;
    fail) [ "$status" -eq 1 ] && grep -Fq "shipyard-updater-adaptive $package fail " "$work/facts" && grep -Fq "$2" "$work/log" || fail "$2" ;;
  esac
  awk -F '\t' -v v="$1" '$1=="result" && $2=="updater" && $3==v {n++} END{exit n!=1}' "$work/report" || fail 'typed updater verdict'
  awk -F '\t' -v v="$1" '$1=="result" && $2=="single-adaptive-artifact" && $3==v {n++} END{exit n!=1}' "$work/report" ||
    fail 'typed single adaptive artifact verdict'
}

repack x86_64,arm64
observe pass
printf 'artifact\tmain\tpackage\t%s\tx86_64,arm64\t644\t-\nartifact\tnotes\tnotes\tRELEASE_NOTES.md\t-\t644\t-\nartifact\tfeed\tfeed\tshipyard.xml\t-\t644\t-\n' \
  "$package" > "$work/inventory"
coverage=$scripts/policy/artifact-fact-coverage.awk
awk -F '\t' -f "$coverage" "$work/inventory" FS=' ' "$work/facts" || fail 'bind the adaptive result to the installed product'
awk '$1!="shipyard-updater-adaptive"' "$work/facts" > "$work/omitted"
if awk -F '\t' -f "$coverage" "$work/inventory" FS=' ' "$work/omitted";then fail 'coverage accepted an omitted adaptive result';fi

other=mavericks-shipyard-alternate-$version.pkg
cp -p "$work/dist/$package" "$work/dist/$other"
sh "$scripts/artifact-facts.sh" "$work/dist" "$version" "$work/repo" > "$work/facts" 2> "$work/log" || fail 'read the two Shipyard packages'
grep -Fxq "shipyard-updater-adaptive $package pass -" "$work/facts" && grep -Fxq "shipyard-updater-adaptive $other pass -" "$work/facts" ||
  fail 'the duplicate case needs two individually valid universal packages'
status=0
sh "$scripts/check-artifact-conformance.sh" --identity-observations "$work/duplicate-report" < "$work/facts" > "$work/log" 2>&1 || status=$?
[ "$status" -eq 1 ] && grep -Fq 'single-adaptive-artifact: expected one Shipyard product package; found 2' "$work/log" ||
  fail 'two valid packages must fail one-artifact admission'
awk -F '\t' '$1=="result" && $2=="single-adaptive-artifact" && $3=="fail"{n++} END{exit n!=1}' "$work/duplicate-report" ||
  fail 'the duplicate case needs a typed failure'
rm -f "$work/dist/$other"

printf 'expected %s\nversioning * counter\nend-of-facts\n' "$version" > "$work/unrelated"
sh "$scripts/check-artifact-conformance.sh" --identity-observations "$work/unrelated-report" < "$work/unrelated" > "$work/log" 2>&1 ||
  fail 'a distribution outside the Shipyard scope'
awk -F '\t' '$1=="result" && $2=="single-adaptive-artifact" && $3=="not-applicable"{n++} END{exit n!=1}' "$work/unrelated-report" ||
  fail 'unrelated subjects need a not-applicable result'

repack x86_64
observe fail 'the Shipyard distribution must admit x86_64 and arm64'
cp -p "$work/x86_64" "$installed/Contents/MacOS/$bin"
cp -p "$work/arm64" "$installed/Contents/MacOS/decoy-arm"
repack x86_64,arm64
observe fail 'the same Shipyard updater executable must have x86_64 and arm64 slices'
cp -p "$work/universal" "$installed/Contents/MacOS/$bin"
cp -Rp "$installed" "$(dirname "$installed")/second-updater.app"
repack arm64,x86_64
observe fail 'expected one registered Shipyard Sparkle updater app'
printf 'PASS: policy-artifact-adaptive-updater\n'
