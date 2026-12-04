#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- package, manifest, and release feed agree on the registry-derived binding.
set -eu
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
printf 'PASS: policy-artifact-feed\n'
