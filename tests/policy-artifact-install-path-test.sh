#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- installed path policy checks the resolved native payload and exact scoped paths.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-install-path.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.2-mavericks.1
pkg=sdl3-$version.pkg
check() {
 name=$1; path=$2; want_status=$3; want_verdict=$4; shift 4
 d=$w/$name
 mkdir -p "$d/dist" "$d/root/usr/local/mavergreen/sdl3/share" "$d/repo"
 printf 'fixture documentation\n' > "$d/root/usr/local/mavergreen/sdl3/share/readme"
 printf '# Fixture\n\n## Conformance deviations\n\n- no-standalone:sdl3: The fixture only installs documentation\n' > "$d/repo/INGREDIENTS.md"
 for reason in "$@";do
  printf '%s\n' "$reason" >> "$d/repo/INGREDIENTS.md"
 done
 mkdir -p "$d/root/$(dirname "$path")"
 case "$path" in
  *.framework)
   inside_framework=usr/local/mavergreen/sdl3/Frameworks/${path##*/}
   mkdir -p "$d/root/$inside_framework/Resources"
   printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>io.macfuse.frameworks.macfuse</string></dict></plist>\n' \
    > "$d/root/$inside_framework/Resources/Info.plist"
   ln -s "/$inside_framework" "$d/root/$path";;
  *)
   printf '<plist version="1.0"><dict><key>Label</key><string>dev.mavergreen.fixture</string></dict></plist>\n' > "$d/root/$path";;
 esac
 sh "$scripts/stage_product.sh" --stage "$d/root" --product sdl3 --name Fixture --version "$version" \
  --scripts-out "$d/installer-scripts" > "$d/stage.log" 2>&1 || { cat "$d/stage.log";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build_component_pkg.sh" --root "$d/root" \
  --identifier dev.mavergreen.sdl3 --version "$version" --install-location / --out "$d/component.pkg" > "$d/build.log" 2>&1 || { cat "$d/build.log";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/set_install_floor.sh" --base-version 1.0.0 \
  --identifier dev.mavergreen.sdl3 --title Fixture --component "$d/component.pkg" \
  --out "$d/dist/$pkg" --host-arch x86_64 >> "$d/build.log" 2>&1 || { cat "$d/build.log";exit 1; }
 producer_status=0
 GITHUB_REPOSITORY=Mavergreen/sdl3 sh "$scripts/artifact-facts.sh" "$d/dist" "$version" "$d/repo" > "$d/facts" 2> "$d/producer.log" || producer_status=$?
 if [ "$want_status" = 2 ];then
  [ "$producer_status" = 1 ] && grep -q 'install-path needs a meaningful subject scope' "$d/producer.log" &&
   grep -q '^abort cannot read conformance deviations' "$d/facts" ||
   { echo "FAIL: $name did not refuse the blanket deviation at production";cat "$d/producer.log" "$d/facts";exit 1; }
 else
  [ "$producer_status" = 0 ] || { echo "FAIL: $name artifact facts failed";cat "$d/producer.log";exit 1; }
  encoded=$(printf '%s' "$path" | sed 's/ /%20/g')
  grep -qxF "installs $pkg $encoded" "$d/facts"
 fi
 status=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$d/report" < "$d/facts" > "$d/check.log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$d/check.log";exit 1; }
 if [ "$want_status" = 2 ];then
  [ ! -e "$d/report" ]
 else
  awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="install-path" && $3==want {n++} END{exit n!=1}' "$d/report" ||
   { echo "FAIL: $name omitted install-path verdict $want_verdict";cat "$d/report";exit 1; }
 fi
}
check agent Library/LaunchAgents/dev.mavergreen.fixture.plist 0 pass
check nested Library/LaunchAgents/dev.mavergreen.fixture/nested.plist 1 fail
check application-support 'Library/Application Support/Mavergreen/fixture' 0 pass
check scoped 'Library/PreferencePanes/fixture file' 0 exempt-with-record '- install-path:Library/PreferencePanes/*: The operating system requires this path'
check unrelated 'Library/IdentityServices/fixture file' 1 fail '- install-path:Library/PreferencePanes/*: The operating system requires this path'
check blanket 'Library/IdentityServices/fixture file' 2 - '- install-path:*: Fixture blanket bypass'
# spec: SKILL.md "Where a product may install" -- an installed path exception and a foreign bundle ID exception apply independently.
check paired Library/Frameworks/macFUSE.framework 0 exempt-with-record \
 '- install-path:Library/Frameworks/macFUSE.framework: Third-party tools look for this framework there' \
 '- bundle-id:io.macfuse.*: Third-party tools match these upstream identifiers'
grep -qxF "bundle $pkg usr/local/mavergreen/sdl3/Frameworks/macFUSE.framework io.macfuse.frameworks.macfuse" "$d/facts"
sh "$scripts/check-artifact-conformance.sh" < "$d/facts" > "$d/default.log" 2>&1 ||
 { echo 'FAIL: ordinary conformance refused both matching deviations';cat "$d/default.log";exit 1; }
for omitted in install-path bundle-id;do
 awk -v rule="$omitted:" '$1!="deviation" || index($2,rule)!=1' "$d/facts" > "$d/missing-$omitted.facts"
 rc=0
 sh "$scripts/check-artifact-conformance.sh" < "$d/missing-$omitted.facts" > "$d/missing-$omitted.out" 2> "$d/missing-$omitted.err" || rc=$?
 [ "$rc" = 1 ] && grep -q "^conformance: $omitted:" "$d/missing-$omitted.err" ||
  { echo "FAIL: the other deviation excused $omitted";cat "$d/missing-$omitted.err";exit 1; }
done
printf 'PASS: policy-artifact-install-path\n'
