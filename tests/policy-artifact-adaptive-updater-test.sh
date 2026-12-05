#!/bin/sh
# platform: host-agnostic -- measures real packaged Mach-O slices using a cross-capable clang22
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
if ! "$CL/bin/clang" -print-targets | grep -q aarch64;then
  echo 'SKIP: need clang22 with an arm64 backend for the universal package fixture'
  exit 77
fi
export NM=$CL/bin/llvm-nm LIPO=$CL/bin/llvm-lipo OTOOL=$CL/bin/llvm-otool STRINGS=$CL/bin/llvm-strings
mkdir -p "$source_app/Contents/MacOS" "$payload/usr/local/mavergreen/shipyard" "$work/repo" "$work/dist"
printf 'int main(void){return 0;}\n' > "$work/updater.c"
fail() { printf 'FAIL: %s\n' "$*" >&2; cat "$work/log" >&2;exit 1; }
for arch in x86_64 arm64;do
  case "$arch" in x86_64)floor=10.9; sdk=10.9 ;; arm64)floor=11.0; sdk=11.3 ;; esac
  "$CL/bin/clang" --no-default-config -nostdlib -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" \
    -target "$arch-apple-macos$floor" -Wl,-e,_main "-Wl,-platform_version,macos,$floor,$sdk" \
    "$work/updater.c" -o "$work/$arch" > "$work/log" 2>&1 || fail "build $arch updater fixture"
done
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
