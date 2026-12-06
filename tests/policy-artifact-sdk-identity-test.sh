#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/sdk-short-derived.md -- final conformance binds the SDK directory, product short and receipt.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
. "$scripts/sdk-pins.sh"
[ "$(shipyard_sdk_short 10.4U)" = sdk10-4u ]
[ "$(shipyard_sdk_short 26.1)" = sdk26-1 ]
w=$(mktemp -d "${TMPDIR:-/tmp}/sdk-identity.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.0-mavericks.1
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
cat > "$w/INGREDIENTS.md" <<'INGREDIENTS'
## Conformance deviations

- no-standalone:sdk10-4u: this package fixture contains headers, no standalone command.
- no-standalone:sdk109: the legacy package fixture contains headers, no standalone command.
- no-standalone:sdk113: the legacy package fixture contains headers, no standalone command.
INGREDIENTS
measure() {
 short=$1; sdk_version=$2; verdict=$3
 stage=$w/stage-$short
 prefix=$stage/usr/local/mavergreen/$short
 mkdir -p "$prefix/SDKs/MacOSX$sdk_version.sdk/usr/include" "$w/dist-$short"
 printf 'int fixture;\n' > "$prefix/SDKs/MacOSX$sdk_version.sdk/usr/include/stdio.h"
 id=dev.mavergreen.longboat.$short
 sh "$scripts/stage_product.sh" --stage "$stage" --product "$short" --name SDK --version "$version" --scripts-out "$w/scripts-$short"
 sh "$scripts/build_component_pkg.sh" --root "$stage" --identifier "$id" --install-location / --version "$version" \
  --scripts "$w/scripts-$short" --out "$w/$short.pkg" > "$w/build" 2>&1 ||
  { cat "$w/build";exit 1; }
 sh "$scripts/set_install_floor.sh" --identifier "$id" --title SDK --base-version 4.12.3 --component "$w/$short.pkg" \
  --out "$w/dist-$short/$short-$version.pkg" >> "$w/build" 2>&1 || { cat "$w/build";exit 1; }
 GITHUB_REPOSITORY=Mavergreen/longboat sh "$scripts/artifact-facts.sh" "$w/dist-$short" "$version" "$w" > "$w/$short.facts"
 rc=0; sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$short.report" \
  < "$w/$short.facts" > "$w/out" 2> "$w/err" || rc=$?
 expected=0; [ "$verdict" != fail ] || expected=1
 [ "$rc" = "$expected" ] ||
  { echo "FAIL: $short carrying $sdk_version returned $rc, want $expected";cat "$w/out" "$w/err";exit 1; }
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="sdk-short-derived" && $3==verdict {found++} END{exit found!=1}' "$w/$short.report" ||
  { echo "FAIL: $short carrying $sdk_version did not produce a typed $verdict";cat "$w/$short.report";exit 1; }
 rc=0; sh "$scripts/check-artifact-conformance.sh" < "$w/$short.facts" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$expected" ] ||
  { echo "FAIL: ordinary conformance for $short carrying $sdk_version returned $rc, want $expected";cat "$w/out" "$w/err";exit 1; }
}
measure sdk11-3 10.9 fail
grep -Fq 'expected sdk10-9 with identifier dev.mavergreen.longboat.sdk10-9' "$w/err"
measure sdk10-9 10.9 pass
measure sdk10-4u 10.4U pass
measure sdk109 10.9 pass
measure sdk113 11.3 pass
printf 'PASS: policy-artifact-sdk-identity\n'
