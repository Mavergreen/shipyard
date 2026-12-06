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
printf '\nNo upstream release notes: this package fixture has no upstream release.\n' >> "$r/INGREDIENTS.md"
printf 'package\tpackage\tsdl3-{version}.pkg\tx86_64\nstandalone\tstandalone\tsdl3-{version}-macos-x86_64.tar.gz\tx86_64\nfeed\tfeed\tsdl3.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="product" {$3="sdl3"} $1=="identity" && $2=="repository" {$3="Mavergreen/sdl3"} {print}' "$w/context" > "$w/sdl3-context"
git -C "$r" add .
git -C "$r" -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm release-artifact-fixture
git -C "$r" remote add origin https://github.com/Mavergreen/sdl3.git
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
MAVERICKS_ROOT="$r" GITHUB_REPOSITORY=Mavergreen/sdl3 sh "$scripts/release-notes.sh" \
 --tag "$v" --version "$v" --product SDL3 --min-os 10.9.5 --out "$w/dist/RELEASE_NOTES.md" \
 --standalone "$w/dist/sdl3-$v-macos-x86_64.tar.gz" > "$w/notes-log" 2>&1
length=$(wc -c < "$w/dist/sdl3-$v.pkg" | tr -d ' ')
render_feed() {
 sh "$scripts/gen_appcast.sh" SDL3 "$v" "https://github.com/Mavergreen/sdl3/releases/download/$v/sdl3-$v.pkg" 10.9.5 "$w/dist/RELEASE_NOTES.md" "sparkle:edSignature=\"x\" length=\"$length\"" > "$w/dist/sdl3.xml"
}
fixture_step=appcast
render_feed
run() {
 mode=$1;name=$2;expected=$3;shift 3;rc=0
 sh "$scripts/policy/artifact-observation.sh" "$mode" --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $mode $name exit $rc expected $expected";cat "$w/error";for log in producer consumer;do [ ! -f "$w/$name/$log.log" ] || cat "$w/$name/$log.log";done;exit 1; }
}
# spec: scripts/check-artifact-conformance.sh -- calibrate the actual package, bundle, agent, standalone, feed and notes before testing unsigned scope.
fixture_step=standalone-notes-agreement
cp "$w/dist/RELEASE_NOTES.md" "$w/canonical-notes"
sed 's|/bin/tool|/bin/invented|g' "$w/canonical-notes" > "$w/dist/RELEASE_NOTES.md"
cmp -s "$w/canonical-notes" "$w/dist/RELEASE_NOTES.md" && { echo 'FAIL: did not alter the archive command';exit 1; }
render_feed
run produce invented-archive-command 1
awk -F '\t' '$1=="result" && $2=="standalone-notes" && $3=="fail" {f++} END{exit f!=1}' "$w/invented-archive-command/observation.tsv"
cp "$w/canonical-notes" "$w/dist/RELEASE_NOTES.md"
render_feed
fixture_step=full-positive-control
run produce complete 0
awk -F '\t' '
 $1=="result" && $2~/^(identifier|bundle-id|launchd-label|base|repository|feed|standalone-notes)$/ && $3=="pass" {passed[$2]++}
 END{exit !(passed["identifier"]==1 && passed["bundle-id"]==1 && passed["launchd-label"]==1 && passed["base"]==1 && passed["repository"]==1 && passed["feed"]==1 && passed["standalone-notes"]==1)}
' "$w/complete/observation.tsv" || { echo 'FAIL: actual package identity, updater bundle, agent, feed, and standalone notes were not all measured';exit 1; }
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
if [ "${SHIPYARD_TEST_FINALIZATION:-false}" = true ];then
 fixture_step=finalization-transition
 finalize() {
  mode=$1;name=$2;expected=$3;shift 3;rc=0
  sh "$scripts/policy/release-final-observation.sh" "$mode" --root "$r" --plan "$w/plan" --dist "$w/dist" --before-evidence "${FINALIZATION_BEFORE_EVIDENCE:-$w/unsigned}" --evidence "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" = "$expected" ] || { echo "FAIL: finalization $mode $name exit $rc expected $expected";cat "$w/error";exit 1; }
 }
 mkdir "$w/race-tools"
 command -v mv > "$w/race-tools/real-mv"
 printf '%s/raced-final\n' "$(CDPATH='' cd "$w" && pwd -P)" > "$w/race-tools/destination"
 RACE_MARKER=$w/race-fired
 printf '%s\n' "$RACE_MARKER" > "$w/race-tools/marker"
 cat > "$w/race-tools/mv" <<'RACE'
#!/bin/sh
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
IFS= read -r real_mv < "$SELF/real-mv"
IFS= read -r destination < "$SELF/destination"
IFS= read -r marker < "$SELF/marker"
if [ "$#" = 2 ] && [ "$2" = "$destination" ];then mkdir "$2";printf 'reached-publication\n' > "$marker";fi
exec "$real_mv" "$@"
RACE
 chmod 755 "$w/race-tools/mv"
 PATH="$w/race-tools:$PATH" finalize produce raced-final 2
 [ -f "$RACE_MARKER" ] || { echo 'FAIL: race fixture did not reach publication';cat "$w/error";exit 1; }
 grep -q 'published final evidence differs from prepared tree' "$w/error" || { echo 'FAIL: race refused for the wrong reason';cat "$w/error";exit 1; }
 [ ! -f "$w/raced-final/observation.tsv" ] || { echo 'FAIL: raced publication exposed a completed top-level report';exit 1; }
 finalize produce finalized 0
 finalize verify finalized 0 --out "$w/finalized-verified"
 # spec: scripts/prepare-release-assets.sh -- reuse producer validation when the publisher is supplied complete source-bound final context.
 if ! PUBLISHER_RELEASE_PLAN="$w/plan" PUBLISHER_BEFORE_EVIDENCE="$w/unsigned" \
  PUBLISHER_FINAL_EVIDENCE="$w/finalized" GITHUB_REPOSITORY=Mavergreen/sdl3 GITHUB_OUTPUT="$w/publisher-output" \
  sh "$scripts/prepare-release-assets.sh" "$r" "$w/dist" RELEASE_NOTES.md "$v" required false > "$w/publisher-log" 2>&1;then
  cat "$w/publisher-log";exit 1
 fi
 grep -qF "verified final producer evidence for Mavergreen/sdl3 $v" "$w/publisher-log"
 grep -qxF "$w/dist/sdl3-$v.pkg" "$w/publisher-output"
 fixture_step=publisher-final-byte-replay
 mkdir "$w/replay-bundle"
 cp "$w/plan" "$w/replay-bundle/plan.tsv"
 cp -pR "$w/unsigned" "$w/replay-bundle/before"
 cp -pR "$w/finalized" "$w/replay-bundle/final"
 replay_target=$(git -C "$r" rev-parse HEAD)
 replay_mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$w/plan")
 replay_assets() {
  expected=$1;reason=$2;product=$3;mode=$4;target=$5;rc=0
  rm -f "$w/replay-outputs"
  PUBLISHER_FINAL_BYTE_REPLAY="${REPLAY_EVIDENCE_BUNDLE:-$w/replay-bundle}" PUBLISHER_FINAL_REPLAY_PRODUCT="$product" \
   PUBLISHER_FINAL_REPLAY_MODE="$mode" PUBLISHER_FINAL_REPLAY_TARGET="$target" \
   GITHUB_REPOSITORY=Mavergreen/sdl3 GITHUB_OUTPUT="$w/replay-outputs" \
   sh "$scripts/prepare-release-assets.sh" "$r" "$w/dist" RELEASE_NOTES.md "$v" required false > "$w/replay-publisher-log" 2>&1 || rc=$?
  [ "$rc" = "$expected" ] && grep -qF "$reason" "$w/replay-publisher-log" || { echo "FAIL: final-byte replay $rc expected $expected ($reason)";cat "$w/replay-publisher-log";exit 1; }
  if [ "$expected" != 0 ];then [ ! -e "$w/replay-outputs" ] || exit 1;fi
 }
 replay_assets 0 'verified final-byte replay' sdl3 "$replay_mode" "$replay_target"
 grep -qxF "$w/dist/sdl3-$v.pkg" "$w/replay-outputs"
 replay_assets 1 'plan differs from the checked repository, product, mode or tag' other "$replay_mode" "$replay_target"
 replay_assets 1 'plan differs from the checked repository, product, mode or tag' sdl3 invalid "$replay_target"
 replay_assets 1 'checkout is not the exact publish target' sdl3 "$replay_mode" 0000000000000000000000000000000000000000
 printf 'unplanned\n' > "$w/dist/extra"
 replay_assets 1 'final producer evidence did not verify' sdl3 "$replay_mode" "$replay_target"
 rm "$w/dist/extra"
 chmod +x "$w/dist/RELEASE_NOTES.md"
 replay_assets 1 'final producer evidence did not verify' sdl3 "$replay_mode" "$replay_target"
 chmod 644 "$w/dist/RELEASE_NOTES.md"
 touch "$w/replay-bundle/extra"
 replay_assets 1 'Unexpected final-byte replay bundle entry' sdl3 "$replay_mode" "$replay_target"
 rm "$w/replay-bundle/extra"
 # spec: .github/workflows/publish-release.yml -- archive extraction gives both downloaded trees regular file mode 0644 and directory mode 0755.
 actions_download_modes() {
  find "$1" -type f -exec chmod 644 {} +
  find "$1" -type d -exec chmod 755 {} +
 }
 fixture_step=replay-after-actions-download
 actions_download_modes "$w/dist"
 actions_download_modes "$w/replay-bundle"
 replay_assets 1 'final producer evidence did not verify' sdl3 "$replay_mode" "$replay_target"
 mv "$w/dist/sdl3.xml" "$w/dist/RELEASE_NOTES.md" "$w/late/"
 run produce transfer-ready-before 0 --phase before-sign
 mv "$w/late/sdl3.xml" "$w/late/RELEASE_NOTES.md" "$w/dist/"
 fixture_step=publisher-bundle-producer
 FINALIZATION_BEFORE_EVIDENCE=$w/transfer-ready-before
 chmod 600 "$FINALIZATION_BEFORE_EVIDENCE/facts.txt"
 sh "$scripts/policy/snapshot.sh" --tree --root "$FINALIZATION_BEFORE_EVIDENCE" --out "$w/input-before-tree"
 sh "$scripts/policy/snapshot.sh" --tree --root "$w/dist" --out "$w/input-dist-tree"
 (umask 077 && finalize bundle transport-ready-bundle 0) || exit 1
 sh "$scripts/policy/snapshot.sh" --tree --root "$FINALIZATION_BEFORE_EVIDENCE" --out "$w/after-before-tree"
 sh "$scripts/policy/snapshot.sh" --tree --root "$w/dist" --out "$w/after-dist-tree"
 cmp -s "$w/input-before-tree" "$w/after-before-tree"
 cmp -s "$w/input-dist-tree" "$w/after-dist-tree"
 find "$w/transport-ready-bundle" \( -type d ! -perm 0755 -o -type f ! -perm 0644 \) -print > "$w/transport-modes"
 [ ! -s "$w/transport-modes" ] || { echo 'FAIL: producer returned transport-incompatible evidence modes';exit 1; }
 actions_download_modes "$w/transport-ready-bundle"
 REPLAY_EVIDENCE_BUNDLE=$w/transport-ready-bundle replay_assets 0 'verified final-byte replay' sdl3 "$replay_mode" "$replay_target"
 grep -qxF "$w/dist/sdl3-$v.pkg" "$w/replay-outputs"
 # spec: scripts/policy/artifact-readers.sh -- an identical executable at a different invocation cannot replay downloaded evidence.
 mkdir "$w/replay-reader-alias"
 ln -s "$LIPO" "$w/replay-reader-alias/llvm-lipo"
 REPLAY_EVIDENCE_BUNDLE=$w/transport-ready-bundle LIPO="$w/replay-reader-alias/llvm-lipo" \
  replay_assets 1 'selected reader context changed since observation' sdl3 "$replay_mode" "$replay_target"
 reject_bundle() {
  name=$1;reason=$2
  finalize bundle "$name" 2
  [ ! -e "$w/$name" ] && grep -qF "$reason" "$w/error" || { cat "$w/error";exit 1; }
 }
 chmod 700 "$w/dist"
 reject_bundle bad-dist-directory-mode 'distribution must use mode 0755 for directories and 0644 for files'
 chmod 755 "$w/dist"
 chmod 600 "$w/dist/RELEASE_NOTES.md"
 reject_bundle bad-dist-file-mode 'distribution must use mode 0755 for directories and 0644 for files'
 chmod 644 "$w/dist/RELEASE_NOTES.md"
 mkdir "$w/dist/empty"
 reject_bundle unplanned-dist-directory 'distribution must be a flat regular tree without links'
 rmdir "$w/dist/empty"
 printf 'unplanned\n' > "$w/dist/extra"
 chmod 644 "$w/dist/extra"
 reject_bundle unplanned-dist-file 'complete final distribution is required'
 rm "$w/dist/extra"
 ln "$w/dist/RELEASE_NOTES.md" "$w/dist-notes-link"
 reject_bundle linked-dist-input 'distribution must be a flat regular tree without links'
 rm "$w/dist-notes-link"
 touch "$FINALIZATION_BEFORE_EVIDENCE/extra"
 reject_bundle unplanned-before 'before-sign evidence has an unexpected file layout'
 rm "$FINALIZATION_BEFORE_EVIDENCE/extra"
 ln "$FINALIZATION_BEFORE_EVIDENCE/facts.txt" "$w/before-facts-link"
 reject_bundle linked-before 'before-sign evidence must be a flat regular tree without links'
 rm "$w/before-facts-link"
 cp -p "$FINALIZATION_BEFORE_EVIDENCE/facts.txt" "$w/before-facts-saved"
 printf 'stale evidence\n' >> "$FINALIZATION_BEFORE_EVIDENCE/facts.txt"
 reject_bundle stale-before 'fresh passing before-sign evidence for unchanged selected bytes is required'
 cp -p "$w/before-facts-saved" "$FINALIZATION_BEFORE_EVIDENCE/facts.txt"
 unset FINALIZATION_BEFORE_EVIDENCE
 cp -p "$w/dist/RELEASE_NOTES.md" "$w/notes-saved"
 printf '# SDL3 %s\n\n- Changed final notes.\n' "$v" > "$w/dist/RELEASE_NOTES.md"
 finalize verify finalized 2 --out "$w/changed-final-notes"
 [ ! -e "$w/changed-final-notes" ] || { echo 'FAIL: changed late bytes retained final proof';exit 1; }
 cp -p "$w/notes-saved" "$w/dist/RELEASE_NOTES.md"
 cp -p "$w/finalized/observation.tsv" "$w/final-report-saved"
 printf 'forged\n' >> "$w/finalized/observation.tsv"
 finalize verify finalized 2 --out "$w/forged-final-report"
 [ ! -e "$w/forged-final-report" ] || { echo 'FAIL: forged final report retained proof';exit 1; }
 cp -p "$w/final-report-saved" "$w/finalized/observation.tsv"
 mkdir "$w/reserved-final";printf 'keep\n' > "$w/reserved-final/sentinel"
 finalize produce reserved-final 2
 [ "$(cat "$w/reserved-final/sentinel")" = keep ] || { echo 'FAIL: finalization overwrote existing destination';exit 1; }
 awk -F '\t' '$1=="identity" && $2=="scope" && $3=="release-final-conformance-observation" {scope=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} $1=="result" && $2=="release-final-conformance" && $3=="pass" {pass=1} END{exit !(scope && authority && pass)}' "$w/finalized-verified" || { echo 'FAIL: finalization scope/authority';exit 1; }
 cp -p "$w/dist/sdl3-$v.pkg" "$w/package-saved"
 printf 'changed package bytes\n' >> "$w/dist/sdl3-$v.pkg"
 finalize verify finalized 2 --out "$w/changed-finalized"
 [ ! -e "$w/changed-finalized" ] || { echo 'FAIL: changed selected bytes retained final proof';exit 1; }
 cp -p "$w/package-saved" "$w/dist/sdl3-$v.pkg"
 mv "$w/dist/sdl3.xml" "$w/late/"
 finalize produce missing-final-feed 2
 [ ! -e "$w/missing-final-feed" ] || { echo 'FAIL: incomplete release exposed final evidence';exit 1; }
 mv "$w/late/sdl3.xml" "$w/dist/"
 printf 'unplanned\n' > "$w/dist/extra"
 finalize produce unplanned-final 2
 [ ! -e "$w/unplanned-final" ] || { echo 'FAIL: unplanned release exposed final evidence';exit 1; }
 rm "$w/dist/extra"
 ln -s "$w/main.c" "$w/dist/extra"
 finalize produce linked-final 2
 [ ! -e "$w/linked-final" ] || { echo 'FAIL: linked final inputs exposed evidence';exit 1; }
 rm "$w/dist/extra"
 cp -p "$r/UPSTREAM_VERSION" "$w/source-version-saved"
 printf '1.3\n' > "$r/UPSTREAM_VERSION"
 finalize verify finalized 2 --out "$w/changed-final-source"
 [ ! -e "$w/changed-final-source" ] || { echo 'FAIL: changed source retained final proof';exit 1; }
 cp -p "$w/source-version-saved" "$r/UPSTREAM_VERSION"
 mv "$w/unsigned" "$w/unsigned-saved";cp -pR "$w/complete" "$w/unsigned"
 finalize produce wrong-before-scope 2
 [ ! -e "$w/wrong-before-scope" ] || { echo 'FAIL: full receipt replaced before-sign intent';exit 1; }
 rm -rf "$w/unsigned";mv "$w/unsigned-saved" "$w/unsigned"
fi
[ ! -e "$w/target-ran" ] || { echo 'FAIL: package observation executed a target binary';exit 1; }
fixture_step=before-sign-facts-forgery
SHIPYARD_TEST_ARTIFACT_PHASE=before-sign SHIPYARD_TEST_SCRIPTS="$scripts" sh "$here/tests/policy-artifact-replay-test.sh" > "$w/phase-replay-log" 2>&1 || { cat "$w/phase-replay-log";exit 1; }
printf 'PASS: policy-artifact-before-sign\n'
