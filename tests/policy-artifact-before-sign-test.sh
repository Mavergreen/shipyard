#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-observation.sh -- real package/archive measurements bind unsigned inputs and deferred feed intent; they never verify as final release evidence.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-before-sign.XXXXXX");fixture_step=initialization
trap 'rc=$?;if [ "$rc" != 0 ];then printf "artifact-before-sign: failed during %s\n" "$fixture_step" >&2;for fixture_log in "$w"/*-log;do [ ! -f "$fixture_log" ] || tail -12 "$fixture_log" >&2;done;fi;rm -rf "$w";exit "$rc"' EXIT
fixture_step=source-fixture
release_fixture "$w";r=$w/product
printf 'package\tpackage\tsdl3-{version}.pkg\tx86_64\nstandalone\tstandalone\tsdl3-{version}-macos-x86_64.tar.gz\tx86_64\nfeed\tfeed\tsdl3.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="product" {$3="sdl3"} $1=="identity" && $2=="repository" {$3="Mavergreen/sdl3"} {print}' "$w/context" > "$w/sdl3-context"
git -C "$r" add .
fixture_step=release-plan
sh "$scripts/release-plan.sh" --root "$r" --context "$w/sdl3-context" --out "$w/plan"
v=$(awk -F '\t' '$1=="identity" && $2=="version" {print $3}' "$w/plan")
fixture_step=compiler
cl=$(sh "$scripts/fetch_clang22.sh" "$scripts/../components/clang22")
fixture_step=sdk
sdk=$(sh "$scripts/fetch_sdk.sh")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;NM=$cl/bin/llvm-nm;AR=$cl/bin/llvm-ar;STRINGS=$cl/bin/llvm-strings
export LIPO OTOOL NM AR STRINGS
updater_path=$(sh "$scripts/product-name.sh" updater-app sdl3)
updater_name=$(basename "$updater_path");updater_exec=${updater_name%.app};updater=$w/$updater_name
mkdir -p "$w/payload/usr/local/mavergreen/sdl3/bin" "$updater/Contents/MacOS" "$w/dist" "$w/late"
printf '#include <stdio.h>\nint main(void){FILE *f=fopen("%s/target-ran","w");if(f){fputs("executed",f);fclose(f);}return 99;}\n' "$w" > "$w/main.c"
fixture_step=compile
"$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$sdk" -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/payload/usr/local/mavergreen/sdl3/bin/tool"
cp -p "$w/payload/usr/local/mavergreen/sdl3/bin/tool" "$updater/Contents/MacOS/$updater_exec"
fixture_step=updater-identity
bundle=$(sh "$scripts/product-name.sh" updater-bundle-id sdl3)
feed=$(sh "$scripts/product-name.sh" feed sdl3)
printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>%s</string><key>CFBundleShortVersionString</key><string>%s</string><key>LSMinimumSystemVersion</key><string>10.9.5</string><key>SUFeedURL</key><string>%s</string></dict></plist>\n' "$bundle" "$updater_exec" "$v" "$v" "$feed" > "$updater/Contents/Info.plist"
fixture_step=stage-product
sh "$scripts/stage_product.sh" --stage "$w/payload" --product sdl3 --name SDL3 --version "$v" --scripts-out "$w/install-scripts" --updater-app "$updater" > "$w/staging-log" 2>&1
fixture_step=component-package
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.sdl3 --version "$v" --install-location / --scripts "$w/install-scripts" --out "$w/component.pkg" > "$w/package-log" 2>&1
fixture_step=distribution
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/set_install_floor.sh" --base-version 1.0.0 --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/component.pkg" --out "$w/dist/sdl3-$v.pkg" --host-arch x86_64 >> "$w/package-log" 2>&1
fixture_step=standalone
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/stage_standalone.sh" "$w/payload" sdl3 "$v" x86_64 "$w/dist/sdl3-$v-macos-x86_64.tar.gz" > "$w/archive-log" 2>&1
printf '# SDL3 %s\n\n- Fixture package for native inspection.\n' "$v" > "$w/dist/RELEASE_NOTES.md"
length=$(wc -c < "$w/dist/sdl3-$v.pkg" | tr -d ' ')
fixture_step=appcast
sh "$scripts/gen_appcast.sh" SDL3 "$v" "https://github.com/Mavergreen/sdl3/releases/download/$v/sdl3-$v.pkg" 10.9.5 "$w/dist/RELEASE_NOTES.md" "sparkle:edSignature=\"x\" length=\"$length\"" > "$w/dist/sdl3.xml"
run() {
 mode=$1;name=$2;expected=$3;shift 3;rc=0
 sh "$scripts/policy/artifact-observation.sh" "$mode" --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $mode $name exit $rc expected $expected";cat "$w/error";if [ -f "$w/$name/consumer.log" ];then cat "$w/$name/consumer.log";fi;exit 1; }
}
# spec: scripts/check-artifact-conformance.sh -- calibrate the actual package, bundle, agent, standalone, feed and notes before testing unsigned scope.
fixture_step=full-positive-control
run produce complete 0
mv "$w/dist/sdl3.xml" "$w/dist/RELEASE_NOTES.md" "$w/late/"
fixture_step=unsigned-producer
run produce unsigned 0 --phase before-sign
awk -F '\t' '$1=="identity" && $2=="scope" && $3=="artifact-conformance-before-sign-observation" {scope=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} $1=="result" && $2=="artifact-conformance-before-sign" && $3=="pass" {pass=1} END{exit !(scope && authority && pass)}' "$w/unsigned/observation.tsv" || { echo 'FAIL: unsigned producer claimed final conformance';exit 1; }
updater_member=$(printf '%s/Contents/MacOS/%s' "$updater_path" "$updater_exec" | sed -e 's/%/%25/g' -e 's/ /%20/g')
awk -v pkg="sdl3-$v.pkg" -v archive="sdl3-$v-macos-x86_64.tar.gz" -v updater="$updater_member" -v main="sdl3-$v/bin/tool" '$1=="macho" && $2==pkg && $3=="usr/local/mavergreen/sdl3/bin/tool" {p++} $1=="macho" && $2==pkg && $3==updater {u++} $1=="macho" && $2==archive && $3==main {a++} END{exit p!=1 || u!=1 || a!=1}' "$w/unsigned/facts.txt" || { echo 'FAIL: actual package/updater/archive native members were not all observed';exit 1; }
run verify unsigned 0 --phase before-sign --out "$w/unsigned-verified"
mv "$w/late/sdl3.xml" "$w/late/RELEASE_NOTES.md" "$w/dist/"
run verify unsigned 2 --out "$w/unsigned-as-final"
[ ! -e "$w/unsigned-as-final" ] || { echo 'FAIL: before-sign observations substituted for final proof';exit 1; }
run verify complete 0 --out "$w/full-verified"
[ ! -e "$w/target-ran" ] || { echo 'FAIL: package observation executed a target binary';exit 1; }
fixture_step=before-sign-facts-forgery
SHIPYARD_TEST_ARTIFACT_PHASE=before-sign SHIPYARD_TEST_SCRIPTS="$scripts" sh "$here/tests/policy-artifact-replay-test.sh" > "$w/phase-replay-log" 2>&1 || { cat "$w/phase-replay-log";exit 1; }
printf 'PASS: policy-artifact-before-sign\n'
