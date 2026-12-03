#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-readers.sh -- actual package/archive decoder invocations belong to fresh conformance context; identical reader bytes through a different alias cannot reuse saved measurements.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/archive-reader-context.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
sed 's/widget/sdl3/g' "$w/context" > "$w/sdl3-context"
printf 'package\tpackage\tsdl3-{version}.pkg\tx86_64\nstandalone\tstandalone\tsdl3-{version}-macos-x86_64.tar.gz\tx86_64\n' > "$r/release-artifacts.tsv"
mkdir -p "$w/payload/usr/local/mavergreen/sdl3/share/doc" "$w/dist"
printf 'artifact observation fixture\n' > "$w/payload/usr/local/mavergreen/sdl3/share/doc/README"
sh "$here/scripts/stage_product.sh" --stage "$w/payload" --product sdl3 --name SDL3 --version 1.2-mavericks.1 --scripts-out "$w/install-scripts" > "$w/staging.log" 2>&1
package() {
 version=$1
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.sdl3 --version "$version" --install-location / --scripts "$w/install-scripts" --out "$w/component.pkg" > "$w/package.log" 2>&1
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/component.pkg" --out "$w/dist/sdl3-1.2-mavericks.1.pkg" --host-arch x86_64 >> "$w/package.log" 2>&1
}
package 1.2-mavericks.1
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/stage_standalone.sh" "$w/payload" sdl3 1.2-mavericks.1 x86_64 "$w/dist/sdl3-1.2-mavericks.1-macos-x86_64.tar.gz" > "$w/standalone.log" 2>&1
cp "$w/dist/sdl3-1.2-mavericks.1.pkg" "$w/original.pkg"
mkdir "$w/normal"
for tool in cpio gzip tar;do
 command -v "$tool" > "$w/real-$tool"
 mkdir "$w/broken-$tool"
 ln -s ../reader "$w/normal/$tool"
 ln -s ../reader "$w/broken-$tool/$tool"
done
cat > "$w/reader" <<'READER'
#!/bin/sh
tool=${0##*/};directory=${0%/*}
case "$0" in
 */broken-*/*)
  printf invoked > "$directory/../$tool.executed"
  [ "${GH_TOKEN+x}" != x ] || printf seen > "$directory/../credential-seen"
  exit 44;;
esac
IFS= read -r program < "$directory/../real-$tool"
exec "$program" "$@"
READER
chmod 755 "$w/reader"
PATH="$w/normal:$PATH";export PATH
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/sdl3-context" --out "$w/plan"
sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/conformance" > "$w/out" 2> "$w/error" || { echo 'FAIL: genuine delegating archive reader fixture';cat "$w/error";exit 1; }
for tool in cpio gzip tar;do
 rc=0
 PATH="$w/broken-$tool:$PATH" GH_TOKEN=fixture-not-secret sh "$here/scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/conformance" --out "$w/stale-$tool" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/stale-$tool" ] || { echo "FAIL: changed $tool invocation accepted saved conformance ($rc)";cat "$w/error";exit 1; }
 [ ! -e "$w/$tool.executed" ] || { echo "FAIL: verifier executed stale $tool metadata reader";exit 1; }
 rc=0
 PATH="$w/broken-$tool:$PATH" GH_TOKEN=fixture-not-secret sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/broken-$tool-proof" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ -e "$w/$tool.executed" ] || { echo "FAIL: broken $tool did not actually block fresh observation ($rc)";cat "$w/error";exit 1; }
 [ ! -e "$w/credential-seen" ] || { echo 'FAIL: native reader received caller credential';exit 1; }
done
printf 'PASS: policy-artifact-archive-readers\n'
