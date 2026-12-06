#!/bin/sh
# platform: host-agnostic
#   usage: stage-pkg-from-archive-test.sh
#          scripts/stage_pkg_from_archive.sh: an archive stage_standalone.sh made from a pkg root, its
#          bundled requirement among the tree, stages back into that root's tree and app less the
#          bundle and plus the pkg-only path, a bin/ link into the app absolute again, which
#          stage_product.sh and build_component_pkg.sh then take as today. A script naming a declared
#          requires' prefix passes only given that --requires. It refuses an archive the checker
#          refuses, a bundle that is not a declared requires, and a root already holding the tree or
#          an app (exit 1), leaving the root as it was, and a usage or naming error (exit 2).
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts"
E="$S/policy/rules/stage-pkg-from-archive.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/stage-pkg-from-archive.XXXXXX")"; trap 'chmod -R u+w "$w" 2>/dev/null; rm -rf "$w"' EXIT
fail() { echo "FAIL: stage-pkg-from-archive: $*"; exit 1; }
want() {  # $1 = exit status, $2 = label, then the arguments
  _want="$1" _label="$2"; shift 2
  rc=0; sh "$E" "$@" > "$w/out" 2> "$w/err" || rc=$?
  [ "$rc" -eq "$_want" ] || fail "$_label: exit $rc, want $_want: $(cat "$w/err")"
}
export SOURCE_DATE_EPOCH=1700000000
mkdir "$w/repo"

R0="$w/root0"; T0="$R0/usr/local/mavergreen/w"
mkdir -p "$T0/bin" "$T0/libexec/w/bundled/clang22/bin" "$T0/share/w" "$R0/Applications/X.app/Contents/MacOS"
printf '#!/bin/sh\nexec "$(dirname "$0")/../libexec/w/bundled/clang22/bin/clang" "$@"\n' > "$T0/bin/w"
printf '#!/bin/sh\necho clang\n' > "$T0/libexec/w/bundled/clang22/bin/clang"
printf '#!/bin/sh\necho x\n' > "$R0/Applications/X.app/Contents/MacOS/x"
chmod 755 "$T0/bin/w" "$T0/libexec/w/bundled/clang22/bin/clang" "$R0/Applications/X.app/Contents/MacOS/x"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n  <key>CFBundleIdentifier</key>\n  <string>dev.mavergreen.x</string>\n</dict>\n</plist>\n' > "$R0/Applications/X.app/Contents/Info.plist"
chmod 664 "$R0/Applications/X.app/Contents/Info.plist"
printf '1.0\n' > "$T0/share/w/version"; chmod 600 "$T0/share/w/version"
ln -s /Applications/X.app/Contents/MacOS/x "$T0/bin/x"
mkdir "$w/dist"
A="$w/dist/w-1.0-macos-x86_64.tar.gz"
sh "$S/stage_standalone.sh" "$R0" w 1.0 x86_64 "$A" > /dev/null 2> "$w/err" || fail "stage_standalone.sh could not make the archive: $(cat "$w/err")"
L="$w/bundled"; printf 'clang22 libexec/w/bundled/clang22\n' > "$L"
mkdir -p "$w/hooks/mavergreen"; printf '#!/bin/sh\n' > "$w/hooks/mavergreen/uninstall"; chmod 755 "$w/hooks/mavergreen/uninstall"

R="$w/root"
want 0 "an archive-first stage" --repo "$w/repo" --requires 'clang22>=22.1' --pkg-only "$w/hooks/mavergreen=libexec/mavergreen" "$A" "$L" "$R"
# spec: scripts/stage_pkg_from_archive.sh -- public staging consumes the checker's private extraction and preserves its archive modes.
mkdir "$w/tar-tools"
FIXTURE_TAR=$(command -v tar);export FIXTURE_TAR
FIXTURE_TAR_TRACE=$w/tar-extractions;export FIXTURE_TAR_TRACE
cat > "$w/tar-tools/tar" <<'TAR'
#!/bin/sh
# platform: host-agnostic
case "$1" in
 -xzf|-xpzf) printf '%s\n' "$2" >> "$FIXTURE_TAR_TRACE" || exit 1 ;;
esac
exec "$FIXTURE_TAR" "$@"
TAR
chmod 755 "$w/tar-tools/tar"
traced=$w/traced-stage
(umask 077; PATH="$w/tar-tools:$PATH" sh "$S/stage_pkg_from_archive.sh" --repo "$w/repo" --requires 'clang22>=22.1' \
 --pkg-only "$w/hooks/mavergreen=libexec/mavergreen" "$A" "$L" "$traced") > "$w/traced.out" 2> "$w/traced.err" ||
 fail "public archive staging failed under mixed modes: $(cat "$w/traced.err")"
[ "$(wc -l < "$FIXTURE_TAR_TRACE" | tr -d ' ')" = 1 ] || fail "public staging extracted the archive more than once: $(cat "$FIXTURE_TAR_TRACE")"
grep -q '/observed.tar.gz$' "$FIXTURE_TAR_TRACE" || fail "staging did not consume the privately validated archive"
traced_info=$traced/Applications/X.app/Contents/Info.plist
traced_bin=$traced/Applications/X.app/Contents/MacOS/x
[ "$(ls -l "$traced_info" | cut -c1-10)" = '-rw-rw-r--' ] || fail "the validated app plist keeps its archive mode"
[ "$(ls -l "$traced_bin" | cut -c1-10)" = '-rwxr-xr-x' ] || fail "the validated app executable keeps its archive mode"
[ "$(readlink "$traced/usr/local/mavergreen/w/bin/x")" = /Applications/X.app/Contents/MacOS/x ] ||
 fail "public staging still restores the app link"
mkdir -p "$w/want/usr/local/mavergreen"
cp -pRP "$R0/." "$w/want/"
rm -rf "$w/want/usr/local/mavergreen/w/libexec/w"
cp -pRP "$w/hooks/mavergreen" "$w/want/usr/local/mavergreen/w/libexec/"
(cd "$w/want" && find . | LC_ALL=C sort) > "$w/want.list" || exit 1
(cd "$R" && find . | LC_ALL=C sort) > "$w/got.list" || exit 1
diff "$w/want.list" "$w/got.list" > "$w/diff" || fail "the staged root is the pkg root less the bundle, plus the pkg-only path: $(cat "$w/diff")"
[ "$(readlink "$R/usr/local/mavergreen/w/bin/x")" = /Applications/X.app/Contents/MacOS/x ] \
  || fail "a bin/ link into the app is absolute again: $(readlink "$R/usr/local/mavergreen/w/bin/x")"
rm "$w/want/usr/local/mavergreen/w/bin/x" "$R/usr/local/mavergreen/w/bin/x"
diff -r "$w/want" "$R" > "$w/diff" 2>&1 || fail "every staged file is the pkg root's: $(cat "$w/diff")"
ln -s /Applications/X.app/Contents/MacOS/x "$R/usr/local/mavergreen/w/bin/x"
[ "$(ls -l "$R/usr/local/mavergreen/w/share/w/version" | cut -c1-10)" = "-rw-------" ] || fail "a file keeps its mode"
[ -x "$R/usr/local/mavergreen/w/bin/w" ] || fail "an executable keeps its mode"

{ cat "$S/product-names"; printf 'w dev.mavergreen.w w\n'; } > "$w/product-names"
MAVERGREEN_PRODUCT_NAMES="$w/product-names" sh "$S/stage_product.sh" --stage "$R" --product w --name W --version 1.0 --requires 'clang22>=22.1' --scripts-out "$w/scripts" > /dev/null 2> "$w/err" \
  || fail "stage_product.sh takes the staged root: $(cat "$w/err")"
[ -f "$R/usr/local/mavergreen/w/mavergreen.plist" ] || fail "stage_product.sh writes the manifest into the derived tree"
out="$(sh "$S/build_component_pkg.sh" --root "$R" --identifier dev.mavergreen.w --version 1.0 --install-location / \
  --scripts "$w/scripts" --out "$w/w.pkg" 2> "$w/err")" || fail "build_component_pkg.sh takes the staged root: $(cat "$w/err")"
[ "$out" = "$w/w.pkg" ] && [ -s "$w/w.pkg" ] || fail "build_component_pkg.sh builds the pkg: $out"
sh "$S/pkg_read.sh" payload "$w/w.pkg" dev.mavergreen.w "$w/packed-mode-check" > /dev/null 2> "$w/err" ||
 fail "read packaged modes: $(cat "$w/err")"
[ "$(ls -l "$w/packed-mode-check/Applications/X.app/Contents/Info.plist" | cut -c1-10)" = '-rw-r--r--' ] ||
 fail 'package writing still normalizes the staged plist group-write bit'
[ -x "$w/packed-mode-check/Applications/X.app/Contents/MacOS/x" ] || fail 'the packaged app remains executable'


# spec: scripts/policy/archive-primary-measure.sh -- compare a real packed volume against the same tracked source list and native derivation.
mkdir -p "$w/repo/packaging"
cp "$L" "$w/repo/packaging/w.standalone-bundled"
. "$here/lib/policy_archive_recipe_fixture.sh"
policy_archive_recipe_fixture "$w/repo" w "$here/.."
git -C "$w/repo" init -q
git -C "$w/repo" add .github build packaging
git -C "$w/repo" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'declare archived bundled paths'
measure() { sh "$S/policy/archive-primary-measure.sh" "$w/repo" "$A" "$1" > "$w/out" 2> "$w/err"; }
measure "$w/w.pkg" || fail "the emitted pkg contains the archive-derived tree and restored app: $(cat "$w/err")"
grep -q 'preserved .* derived paths' "$w/out" || fail 'the paired artifact comparison must describe its observation'
cp -p "$R/usr/local/mavergreen/w/bin/w" "$w/original-w"
printf '#!/bin/sh\necho pkg-only replacement\n' > "$R/usr/local/mavergreen/w/bin/w"
sh "$S/build_component_pkg.sh" --root "$R" --identifier dev.mavergreen.w --version 1.0 --install-location / \
  --scripts "$w/scripts" --out "$w/changed.pkg" > "$w/out" 2> "$w/err" || fail "build changed package: $(cat "$w/err")"
status=0;measure "$w/changed.pkg" || status=$?
[ "$status" = 1 ] && grep -Fq 'usr/local/mavergreen/w/bin/w differs from the derived file bytes' "$w/err" ||
  fail "a bundled-list declaration must not hide changed packaged bytes: $(cat "$w/err")"
cp "$w/w.pkg" "$w/dist/w-1.0.pkg"
artifact_facts() { MAVERGREEN_PRODUCT_NAMES="$w/product-names" sh "$S/artifact-facts.sh" "$w/dist" 1.0 "$w/repo" > "$w/facts" 2> "$w/err"; }
artifact_facts || fail "collect validated archive-first evidence: $(cat "$w/err")"
grep -Fxq 'standalone-derivation w-1.0-macos-x86_64.tar.gz pass w-1.0.pkg -' "$w/facts" ||
  fail 'artifact fact production must bind the verified package and archive'
grep -Fxq 'bundled-requires w-1.0-macos-x86_64.tar.gz pass w-1.0.pkg -' "$w/facts" ||
  fail 'artifact fact production must bind the verified bundled paths to their pair'
grep -Fxq 'archive-primary w-1.0-macos-x86_64.tar.gz pass w-1.0.pkg -' "$w/facts" ||
  fail 'artifact fact production must bind the source recipe to the observed artifact pair'
printf 'artifact\tmain\tpackage\tw-1.0.pkg\tx86_64\t644\t-\nartifact\tarchive\tstandalone\tw-1.0-macos-x86_64.tar.gz\tx86_64\t644\t-\n' > "$w/inventory"
coverage=$S/policy/artifact-fact-coverage.awk
awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/facts" || fail 'the selected archive and package facts must match their inventory'
awk '$1=="standalone-derivation" {$4="unrelated.pkg"} {print}' "$w/facts" > "$w/unpaired"
if awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/unpaired";then
  fail 'an unbound archive derivation package must fail artifact coverage'
fi
awk '$1!="bundled-requires"' "$w/facts" > "$w/no-bundle"
if awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/no-bundle";then
  fail 'a successful archive comparison must provide its matching bundle result'
fi
cp "$w/changed.pkg" "$w/dist/w-1.0.pkg"
artifact_facts || fail "collect mismatched archive-first evidence: $(cat "$w/err")"
grep -Fq 'standalone-derivation w-1.0-macos-x86_64.tar.gz fail w-1.0.pkg ' "$w/facts" ||
  fail 'artifact fact production must expose changed bytes despite the declared bundled list'
grep -Fq 'archive-primary w-1.0-macos-x86_64.tar.gz fail w-1.0.pkg ' "$w/facts" ||
  fail 'a correct source recipe cannot excuse a package that differs from its archive'
grep -Fxq 'bundled-requires w-1.0-macos-x86_64.tar.gz pass w-1.0.pkg -' "$w/facts" ||
  fail 'changed program bytes must preserve the separate bundle result'
status=0;sh "$S/check-artifact-conformance.sh" < "$w/facts" > "$w/out" 2> "$w/err" || status=$?
[ "$status" = 1 ] && grep -Fq 'archive-primary: w-1.0.pkg from w-1.0-macos-x86_64.tar.gz' "$w/err" ||
  fail 'artifact conformance must reject the measured package derivation mismatch'
cp "$w/w.pkg" "$w/dist/w-1.0.pkg"
recipe="$w/repo/packaging/build-pkg.sh"
cp "$recipe" "$w/archive-recipe"
sed '/stage_pkg_from_archive/s@\$work/\$archive@\$work/other.tar.gz@' "$w/archive-recipe" > "$recipe"
artifact_facts || fail "collect mismatched source recipe evidence: $(cat "$w/err")"
grep -Fxq 'standalone-derivation w-1.0-macos-x86_64.tar.gz pass w-1.0.pkg -' "$w/facts" ||
  fail 'paired bytes remain reproducible with an unrelated declared recipe'
grep -Fq 'archive-primary w-1.0-macos-x86_64.tar.gz fail w-1.0.pkg ' "$w/facts" ||
  fail 'matching package bytes cannot excuse a recipe which reads a different archive'
cp "$w/archive-recipe" "$recipe"
cp -p "$w/original-w" "$R/usr/local/mavergreen/w/bin/w"
chmod 644 "$R/usr/local/mavergreen/w/bin/w"
sh "$S/build_component_pkg.sh" --root "$R" --identifier dev.mavergreen.w --version 1.0 --install-location / \
  --scripts "$w/scripts" --out "$w/changed-mode.pkg" > "$w/out" 2> "$w/err" || fail "build mode-change package: $(cat "$w/err")"
status=0;measure "$w/changed-mode.pkg" || status=$?
[ "$status" = 1 ] && grep -Fq 'usr/local/mavergreen/w/bin/w differs from the derived file mode' "$w/err" ||
  fail "the pkg must preserve archive-derived executable permissions: $(cat "$w/err")"
cp -p "$w/original-w" "$R/usr/local/mavergreen/w/bin/w"
mkdir -p "$R/usr/local/mavergreen/w/libexec/w/bundled/clang22"
printf 'unexpected bundled copy\n' > "$R/usr/local/mavergreen/w/libexec/w/bundled/clang22/copy"
sh "$S/build_component_pkg.sh" --root "$R" --identifier dev.mavergreen.w --version 1.0 --install-location / \
  --scripts "$w/scripts" --out "$w/bundled-copy.pkg" > "$w/out" 2> "$w/err" || fail "build duplicate bundle package: $(cat "$w/err")"
status=0;measure "$w/bundled-copy.pkg" || status=$?
[ "$status" = 1 ] && grep -Fq 'still carries the bundled requirement clang22' "$w/err" ||
  fail "the pkg must omit the dependency the archive bundles: $(cat "$w/err")"
rm -rf "$R/usr/local/mavergreen/w/libexec/w"
mkdir -p "$R/usr/local/mavergreen/w/libexec/w/bundled"
sh "$S/build_component_pkg.sh" --root "$R" --identifier dev.mavergreen.w --version 1.0 --install-location / \
  --scripts "$w/scripts" --out "$w/empty-bundle-parent.pkg" > "$w/out" 2> "$w/err" || fail "build package with an empty bundle parent: $(cat "$w/err")"
status=0;measure "$w/empty-bundle-parent.pkg" || status=$?
[ "$status" = 1 ] && grep -Fq 'empty parent of bundled requirement clang22' "$w/err" ||
  fail "the pkg must omit empty directories left by removing a bundle: $(cat "$w/err")"
cp "$w/empty-bundle-parent.pkg" "$w/dist/w-1.0.pkg"
artifact_facts || fail "collect retained empty directory evidence: $(cat "$w/err")"
grep -Fq 'bundled-requires w-1.0-macos-x86_64.tar.gz fail w-1.0.pkg ' "$w/facts" ||
  fail 'artifact fact production must expose the retained empty bundle directory'
status=0;sh "$S/check-artifact-conformance.sh" --identity-observations "$w/bundle-results" \
  < "$w/facts" > "$w/out" 2> "$w/err" || status=$?
[ "$status" -eq 1 ] && awk -F '\t' '$1=="result" && $2=="bundled-requires" && $3=="fail" {seen=1} END {exit !seen}' "$w/bundle-results" ||
  fail "conformance must report the bundled-requires result: $(cat "$w/err")"

rm -rf "$R/usr/local/mavergreen/w/libexec/w"
manifest=$R/usr/local/mavergreen/w/mavergreen.plist
sed 's/clang22/zig/g' "$manifest" > "$w/manifest"
cat "$w/manifest" > "$manifest"
sh "$S/build_component_pkg.sh" --root "$R" --identifier dev.mavergreen.w --version 1.0 --install-location / \
  --scripts "$w/scripts" --out "$w/undeclared-bundle.pkg" > "$w/out" 2> "$w/err" || fail "build package with a missing require: $(cat "$w/err")"
status=0;measure "$w/undeclared-bundle.pkg" || status=$?
[ "$status" = 1 ] && grep -Fq "not among the product's requires" "$w/err" ||
  fail "the package manifest must declare the dependency it replaces: $(cat "$w/err")"
grep -Fxq 'bundled-requires fail' "$w/out" || fail 'a missing installed requirement belongs to the bundle result'

T1="$w/root1/usr/local/mavergreen/n"; mkdir -p "$T1/bin" "$T1/libexec/n/clang22/bin"
printf '#!/bin/sh\nexec /usr/local/mavergreen/clang22/bin/clang "$@"\n' > "$T1/bin/n"; chmod 755 "$T1/bin/n"
printf 'c\n' > "$T1/libexec/n/clang22/bin/clang"
AN="$w/dist/n-1.0-macos-x86_64.tar.gz"
sh "$S/stage_standalone.sh" "$w/root1" n 1.0 x86_64 "$AN" > /dev/null 2>&1 || fail "stage_standalone.sh could not make the archive naming a require"
printf 'clang22 libexec/n/clang22\n' > "$w/nlist"
want 1 "a script naming a prefix with no --requires" --repo "$w/repo" "$AN" "$w/nlist" "$w/rootn"
grep -q 'check-standalone-archive.sh refuses n-1.0-macos-x86_64.tar.gz' "$w/err" || fail "the checker's refusal is named: $(cat "$w/err")"
grep -q 'bin/n' "$w/err" || fail "the checker's finding is shown: $(cat "$w/err")"
[ ! -e "$w/rootn" ] || fail "a refused archive stages nothing"
rc=0
sh "$S/check-standalone-archive.sh" --repo "$w/repo" --extract-out "$w/refused-extraction" "$AN" > "$w/out" 2> "$w/err" || rc=$?
[ "$rc" -eq 1 ] && [ ! -e "$w/refused-extraction" ] && [ ! -e "$w/refused-extraction.standalone-extract-lock" ] ||
 fail 'a refused archive exposes neither the validated tree nor its reservation'
want 0 "a script naming a declared requires' prefix" --repo "$w/repo" --requires clang22 "$AN" "$w/nlist" "$w/rootn"
[ -f "$w/rootn/usr/local/mavergreen/n/bin/n" ] && [ ! -e "$w/rootn/usr/local/mavergreen/n/libexec" ] \
  || fail "the tree is staged without its bundle, and the directories it leaves empty"

want 1 "a bundle that is not a declared requires" --repo "$w/repo" --requires zig "$A" "$L" "$w/root2"
grep -q 'clang22: bundled by' "$w/err" || fail "the undeclared bundle is named: $(cat "$w/err")"
[ ! -e "$w/root2" ] || fail "a refused derivation stages nothing"
want 1 "a pkg-only path under a removed archive bundle" --repo "$w/repo" --requires clang22 \
 --pkg-only "$w/hooks/mavergreen=libexec/w/bundled/clang22/pkg-only" "$A" "$L" "$w/root2"
grep -Fq 'libexec/w/bundled/clang22/pkg-only is inside bundled path libexec/w/bundled/clang22' "$w/err" ||
 fail "the archive's rejected destination and bundle are named"
[ ! -e "$w/root2" ] || fail "a competing bundled path stages nothing"
mkdir -p "$w/root3/usr/local/mavergreen/w"
want 1 "a root already holding the tree" --repo "$w/repo" --requires clang22 "$A" "$L" "$w/root3"
mkdir -p "$w/root4/Applications/X.app"
want 1 "a root already holding the app" --repo "$w/repo" --requires clang22 "$A" "$L" "$w/root4"
[ ! -e "$w/root4/usr/local" ] || fail "a refused app leaves the root as it was"

mkdir "$w/root-blocked"
printf 'unrelated output\n' > "$w/root-blocked/Applications"
want 1 "an app parent is an existing regular file" --repo "$w/repo" --requires clang22 "$A" "$L" "$w/root-blocked"
[ "$(cat "$w/root-blocked/Applications")" = 'unrelated output' ] && [ ! -e "$w/root-blocked/usr" ] ||
  fail "a blocked app parent must leave the existing stage untouched"

mkdir "$w/root-escaped" "$w/outside-apps"
ln -s "$w/outside-apps" "$w/root-escaped/Applications"
want 1 "an app parent is a redirected directory" --repo "$w/repo" --requires clang22 "$A" "$L" "$w/root-escaped"
[ ! -e "$w/outside-apps/X.app" ] && [ ! -e "$w/root-escaped/usr" ] ||
  fail "a redirected app parent must publish nothing"

mkdir "$w/root-allowed"
printf 'unrelated output\n' > "$w/root-allowed/metadata"
want 0 "an existing stage with unrelated data" --repo "$w/repo" --requires clang22 "$A" "$L" "$w/root-allowed"
[ "$(cat "$w/root-allowed/metadata")" = 'unrelated output' ] && [ -d "$w/root-allowed/Applications/X.app" ] ||
  fail "a compatible existing stage keeps unrelated data and receives the package"
mkdir "$w/root-rollback" "$w/move-tools"
printf 'existing contents\n' > "$w/root-rollback/metadata"
FIXTURE_STAGE=$(CDPATH='' cd "$w/root-rollback" && pwd -P)
FIXTURE_MV=$(command -v mv);export FIXTURE_MV FIXTURE_STAGE
cat > "$w/move-tools/mv" <<'MOVE'
#!/bin/sh
# platform: host-agnostic
if [ "${2-}" = "$FIXTURE_STAGE/Applications/X.app" ];then
 [ -d "$FIXTURE_STAGE/usr/local/mavergreen/w" ] || exit 1
 mkdir "$2"
 printf 'incomplete copy\n' > "$2/incomplete"
 exit 1
fi
exec "$FIXTURE_MV" "$@"
MOVE
chmod 755 "$w/move-tools/mv"
PATH="$w/move-tools:$PATH" want 1 "late application publication fails" --repo "$w/repo" --requires clang22 "$A" "$L" "$w/root-rollback"
grep -q 'cannot publish.*Applications/X.app' "$w/err" || fail "the test must reach late publication"
[ "$(cat "$w/root-rollback/metadata")" = 'existing contents' ] &&
 [ "$(find "$w/root-rollback" -mindepth 1 -maxdepth 1 -print)" = "$w/root-rollback/metadata" ] ||
 fail "a late error must remove both new trees, parents, and the staging reservation"

cp "$A" "$w/w-1.0.tar.gz"
want 2 "an archive not named <short>-<version>-macos-<arch>.tar.gz" --requires clang22 "$w/w-1.0.tar.gz" "$L" "$w/root5"
want 2 "no archive" --requires clang22 "$w/dist/v-1.0-macos-x86_64.tar.gz" "$L" "$w/root5"
want 2 "no bundled list" --requires clang22 "$A" "$w/nowhere" "$w/root5"
want 2 "a --requires naming no product" --requires 'Clang' "$A" "$L" "$w/root5"
want 2 "two arguments" "$A" "$L"
want 2 "an unknown option" --plist x "$A" "$L" "$w/root5"
want 2 "a --repo with no value" --repo
[ ! -e "$w/root5" ] || fail "a usage error stages nothing"

echo "PASS: stage-pkg-from-archive"
