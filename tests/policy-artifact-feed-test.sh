#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- package, manifest, and release feed agree on the registry-derived binding.
set -eu
unset GITHUB_REPOSITORY
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-feed.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.2-mavericks.1
pkg=sdl3-$version.pkg
bundle=$(sh "$here/scripts/product-name.sh" updater-bundle-id sdl3)
label=$(sh "$here/scripts/product-name.sh" agent-label sdl3)
app=$(sh "$here/scripts/product-name.sh" updater-app sdl3 | sed 's/ /%20/g')
feed=$(sh "$here/scripts/product-name.sh" feed sdl3)
cat > "$w/base" <<FACTS
expected $version
repository Mavergreen/sdl3
pkg $pkg $version 10.9.5 dev.mavergreen.sdl3
asset $pkg 1000
component $pkg dev.mavergreen.base
component $pkg dev.mavergreen.sdl3
registered sdl3 dev.mavergreen.sdl3 sdl3
derived sdl3 $bundle $label $app $feed
manifest $pkg sdl3 dev.mavergreen.sdl3 sdl3
manifest-line $pkg none
installs $pkg usr/local/mavergreen/sdl3/mavergreen.plist
manifest-origin $pkg usr/local/mavergreen/sdl3/mavergreen.plist dev.mavergreen.sdl3 / file
deviation no-standalone:sdl3 the fixture omits the standalone
FACTS
cat > "$w/app" <<FACTS
manifest-appcast $pkg $feed
bundle $pkg $app $bundle
sparkle $pkg $app $feed
launchd $pkg Library/LaunchAgents/$label.plist $label
FACTS
printf 'asset sdl3.xml 100\nappcast sdl3.xml %s %s 1000 10.9.5\n' "$version" "$pkg" > "$w/feed"
check() {
 name=$1; want_status=$2; want_verdict=$3; shift 3
 cat "$w/base" "$@" > "$w/facts"
 printf 'end-of-facts\n' >> "$w/facts"
 status=0
 sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.tsv" < "$w/facts" > "$w/log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$w/log";exit 1; }
 if [ "$want_status" = 2 ]; then
  [ ! -e "$w/$name.tsv" ]
 else
  awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="feed" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
   { echo "FAIL: $name omitted the feed verdict $want_verdict";cat "$w/$name.tsv";exit 1; }
 fi
}
check derived 0 pass "$w/app" "$w/feed"
sed 's|Library/LaunchAgents/|Library/LaunchDaemons/|' "$w/app" > "$w/daemon"
check wrong-job-domain 1 pass "$w/daemon" "$w/feed"
grep -q 'no unique LaunchAgent' "$w/log"
check missing-feed 1 fail "$w/app"
sed 's/sdl3\.xml/appcast.xml/g' "$w/feed" > "$w/retired"
check retired-feed 1 fail "$w/app" "$w/retired"
printf 'manifest-appcast %s none\n' "$pkg" > "$w/no-updater"
check no-updater 0 pass "$w/no-updater"
check orphan-feed 1 fail "$w/no-updater" "$w/feed"
sed '/^sparkle /d' "$w/app" > "$w/no-poll"
check updater-no-poll 1 fail "$w/no-poll" "$w/feed"
sed '/^manifest-appcast /d' "$w/app" > "$w/no-observation"
check missing-observation 2 - "$w/no-observation" "$w/feed"
sed "s|$feed|https://elsewhere.test/sdl3.xml|" "$w/app" > "$w/foreign"
check foreign-feed 1 fail "$w/foreign" "$w/feed"
printf 'deviation feed:%s The fixture uses an external updater URL\n' "$pkg" > "$w/reason"
check scoped 0 exempt-with-record "$w/foreign" "$w/feed" "$w/reason"
# spec: scripts/policy/explain/updater.md -- the package reader distinguishes an actual LaunchAgent from a same-label daemon.
scripts="$here/scripts"
stage="$w/updater-stage"
updater_app="$w/sdl3-updater.app"
mkdir -p "$stage/usr/local/mavergreen/sdl3/bin" "$updater_app/Contents/MacOS"
printf 'fixture\n' > "$stage/usr/local/mavergreen/sdl3/bin/sdl3"
printf '#!/bin/sh\nexit 0\n' > "$updater_app/Contents/MacOS/sdl3-updater"
chmod 755 "$updater_app/Contents/MacOS/sdl3-updater"
cat > "$updater_app/Contents/Info.plist" <<PLIST
<?xml version="1.0"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$bundle</string>
<key>CFBundleExecutable</key><string>sdl3-updater</string>
<key>SUFeedURL</key><string>$feed</string>
</dict></plist>
PLIST
printf '## Conformance deviations\n\n- no-standalone:sdl3: the fixture covers the package updater.\n' > "$w/INGREDIENTS.md"
SOURCE_DATE_EPOCH=1700000000;export SOURCE_DATE_EPOCH
sh "$scripts/stage_product.sh" --stage "$stage" --scripts-out "$w/installer-scripts" \
 --product sdl3 --name SDL3 --version "$version" --updater-app "$updater_app"
for domain in agent daemon;do
 want=pass; expected=0
 if [ "$domain" = daemon ];then
  mkdir "$stage/Library/LaunchDaemons"
  mv "$stage/Library/LaunchAgents/$label.plist" "$stage/Library/LaunchDaemons/"
  sh "$scripts/render-manifest.sh" --stage "$stage" --product sdl3 --name SDL3 --version "$version" --has-updater
  want=fail; expected=1
 fi
 dist="$w/dist-$domain"; mkdir "$dist"
 sh "$scripts/build_component_pkg.sh" --root "$stage" --identifier dev.mavergreen.sdl3 --version "$version" \
  --install-location / --scripts "$w/installer-scripts" --out "$w/$domain.pkg" > "$w/writer.log" 2>&1 ||
  { cat "$w/writer.log";exit 1; }
 sh "$scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --base-version 4.12.3 \
  --component "$w/$domain.pkg" --out "$dist/$pkg" >> "$w/writer.log" 2>&1 || { cat "$w/writer.log";exit 1; }
 sh "$scripts/stand-in-feeds.sh" "$dist" "$version" > "$w/stand-in.log" 2>&1 || { cat "$w/stand-in.log";exit 1; }
 sh "$scripts/artifact-facts.sh" "$dist" "$version" "$w" > "$w/native-facts"
 rc=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$domain.report" < "$w/native-facts" > "$w/native-log" 2>&1 || rc=$?
 [ "$rc" = "$expected" ] && awk -F '\t' -v expected="$want" '
  $1=="result" && $2=="updater" && $3==expected {n++} END{exit n!=1}
 ' "$w/$domain.report" || { cat "$w/native-log" "$w/$domain.report";exit 1; }
done

printf 'PASS: policy-artifact-feed\n'
