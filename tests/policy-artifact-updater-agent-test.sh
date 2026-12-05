#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/updater-agent-mode.sh -- check the actual built package's scheduled executable and background route without launching its updater.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-updater-agent.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.2-mavericks.1
package=sdl3-$version.pkg
export SOURCE_DATE_EPOCH=1700000000 GITHUB_REPOSITORY=Mavergreen/sdl3
app=$(sh "$scripts/product-name.sh" updater-app sdl3)
name=${app##*/};bin=${name%.app}
bundle=$(sh "$scripts/product-name.sh" updater-bundle-id sdl3)
label=$(sh "$scripts/product-name.sh" agent-label sdl3)
feed=$(sh "$scripts/product-name.sh" feed sdl3)
agent=Library/LaunchAgents/$label.plist
job=$w/root/$agent
mkdir -p "$w/source/$name/Contents/MacOS" "$w/repo" "$w/root/usr/local/mavergreen/sdl3" "$w/dist"
printf 'package fixture\n' > "$w/root/usr/local/mavergreen/sdl3/README"
printf '## Conformance deviations\n\n- no-standalone:sdl3: This fixture exercises the packaged updater.\n' > "$w/repo/INGREDIENTS.md"
printf '#!/bin/sh\n: > "%s/unexpected-launch"\n' "$w" > "$w/source/$name/Contents/MacOS/$bin"
chmod 755 "$w/source/$name/Contents/MacOS/$bin"
cat > "$w/source/$name/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$bundle</string>
  <key>CFBundleExecutable</key><string>$bin</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>SUFeedURL</key><string>$feed</string>
</dict></plist>
PLIST
fail() { printf 'FAIL: %s\n' "$*" >&2;cat "$w/log" >&2;exit 1; }
sh "$scripts/stage_product.sh" --stage "$w/root" --product sdl3 --name SDL3 --version "$version" --scripts-out "$w/scripts" \
  --updater-app "$w/source/$name" > "$w/log" 2>&1 || fail 'stage the updater and native LaunchAgent'
cp "$job" "$w/original"
printf '# SDL3 for Mavericks\n\nA fixture release.\n' > "$w/dist/RELEASE_NOTES.md"
repack() {
  rm -f "$w/component.pkg" "$w/dist/$package"
  sh "$scripts/build_component_pkg.sh" --root "$w/root" --identifier dev.mavergreen.sdl3 --version "$version" --install-location / \
    --scripts "$w/scripts" --out "$w/component.pkg" > "$w/log" 2>&1 || fail 'build the updater component'
  sh "$scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --base-version 1.0.0 \
    --component "$w/component.pkg" --out "$w/dist/$package" >> "$w/log" 2>&1 || fail 'build the updater distribution'
  size=$(wc -c < "$w/dist/$package" | tr -d ' ')
  sh "$scripts/gen_appcast.sh" SDL3 "$version" "https://github.com/Mavergreen/sdl3/releases/download/$version/$package" 10.9.5 \
    "$w/dist/RELEASE_NOTES.md" "sparkle:edSignature=\"x\" length=\"$size\"" > "$w/dist/sdl3.xml"
}
observe() {
  want=$1;reason=${2:-};status=0
  sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/facts" 2> "$w/log" || fail 'read the packaged updater evidence'
  rm -f "$w/report"
  sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/report" < "$w/facts" > "$w/log" 2>&1 || status=$?
  if [ "$want" = pass ];then
    [ "$status" = 0 ] && grep -Fxq "updater-agent-mode $package $agent pass -" "$w/facts" ||
      fail 'the canonical packaged LaunchAgent must pass'
  else
    [ "$status" = 1 ] && grep -Fq "updater-agent-mode $package $agent fail " "$w/facts" && grep -Fq "$reason" "$w/log" ||
      fail "the package must refuse $reason"
  fi
  awk -F '\t' -v want="$want" '$1=="result" && $2=="updater" && $3==want {n++} END{exit n!=1}' "$w/report" ||
    fail "the typed updater observation must report $want"
  [ ! -e "$w/unexpected-launch" ] || fail 'measuring the scheduled route started a packaged program'
}
repack
observe pass
printf 'artifact\tmain\tpackage\t%s\tx86_64\t644\t-\nartifact\tnotes\tnotes\tRELEASE_NOTES.md\t-\t644\t-\nartifact\tfeed\tfeed\tsdl3.xml\t-\t644\t-\n' \
  "$package" > "$w/inventory"
coverage=$scripts/policy/artifact-fact-coverage.awk
awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/facts" || fail 'the measured mode belongs to the installed updater'
awk '$1!="updater-agent-mode"' "$w/facts" > "$w/omitted"
if awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/omitted";then
  fail 'the registered physical updater agent needs a mode observation'
fi

sed 's/--background/--user/' "$w/original" > "$job"
repack
observe fail 'the daily LaunchAgent must use --background'
sed 's|<string>--background</string>|<string>--background</string><string>--user</string>|' "$w/original" > "$job"
repack
observe fail 'the daily LaunchAgent must carry only the background flag'
sed 's|<key>ProgramArguments</key>|<key>Program</key><string>/usr/bin/open</string><key>ProgramArguments</key>|' "$w/original" > "$job"
repack
observe fail 'Program overrides the registered updater executable'
sed 's|<string>/Library/Application Support/Mavergreen/[^<]*</string>|<string>/usr/bin/open</string>|' "$w/original" > "$job"
repack
observe fail 'ProgramArguments names a different executable'
sed -e 's|<array>|<dict><key>0</key>|' -e 's|<string>--background</string>|<key>1</key><string>--background</string>|' \
  -e 's|</array>|</dict>|' "$w/original" > "$job"
repack
observe fail 'ProgramArguments must be an array'
cp "$w/original" "$job"
info="$w/root/${app#/}/Contents/Info.plist"
sed "s|<string>$bin</string>|<string>other-updater</string>|" "$w/source/$name/Contents/Info.plist" > "$info"
repack
observe fail 'the bundle executable differs from the scheduled updater'
printf 'PASS: policy-artifact-updater-agent\n'
