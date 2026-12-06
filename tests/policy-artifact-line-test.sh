#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- installed package lines agree with both the registry and upstream version.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
STEVEDORE=$(sh "$scripts/fetch_stevedore.sh")
export STEVEDORE
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-line.XXXXXX")
trap 'rm -rf "$w"' EXIT
check() {
 name=$1; product=$2; version=$3; line=$4; want_status=$5; want_verdict=$6
 identifier=$(sh "$scripts/product-name.sh" identifier "$product")
 repository=$(sh "$scripts/product-name.sh" repo "$product")
 mkdir -p "$w/$name/dist" "$w/$name/root/usr/local/mavergreen/$product/share" "$w/$name/repo"
 d=$w/$name
 printf 'fixture documentation\n' > "$d/root/usr/local/mavergreen/$product/share/readme"
 printf '# Fixture\n\n## Conformance deviations\n\n- no-standalone:%s: The fixture only installs documentation\n' "$product" > "$d/repo/INGREDIENTS.md"
 if [ "$want_verdict" = exempt-with-record ];then
  printf '%s\n' "- line:$product-$version.pkg: The fixture represents a historical product line" >> "$d/repo/INGREDIENTS.md"
 fi
 set -- --stage "$d/root" --product "$product" --name Fixture --version "$version" --scripts-out "$d/installer-scripts"
 [ -z "$line" ] || set -- "$@" --line "$line"
 sh "$scripts/stage_product.sh" "$@" > "$d/stage.log" 2>&1 || { cat "$d/stage.log";exit 1; }
 recorded_line=$("$STEVEDORE" plist get "$d/root/usr/local/mavergreen/$product/mavergreen.plist" line)
 [ "$recorded_line" = "$line" ] || { echo "FAIL: $name generated line '$recorded_line', expected '$line'";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build_component_pkg.sh" --root "$d/root" \
  --identifier "$identifier" --version "$version" --install-location / --out "$d/component.pkg" > "$d/build.log" 2>&1 || { cat "$d/build.log";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/set_install_floor.sh" --base-version 1.0.0 \
  --identifier "$identifier" --title Fixture --component "$d/component.pkg" \
  --out "$d/dist/$product-$version.pkg" --host-arch x86_64 >> "$d/build.log" 2>&1 || { cat "$d/build.log";exit 1; }
 GITHUB_REPOSITORY=Mavergreen/$repository sh "$scripts/artifact-facts.sh" "$d/dist" "$version" "$d/repo" > "$d/facts"
 awk -v pkg="$product-$version.pkg" -v line="${line:-none}" '$1=="manifest-line" && $2==pkg && $3==line {n++} END{exit n!=1}' "$d/facts"
 status=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$d/report" < "$d/facts" > "$d/check.log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$d/check.log";exit 1; }
 awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="line" && $3==want {n++} END{exit n!=1}' "$d/report" ||
  { echo "FAIL: $name omitted line verdict $want_verdict";cat "$d/report";exit 1; }
 status=0
 sh "$scripts/check-artifact-conformance.sh" < "$d/facts" > "$d/default.log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name ordinary conformance exit $status, expected $want_status";cat "$d/default.log";exit 1; }
}
check default go126 1.26.8-mavericks.2 126 0 pass
check major clang22 22.1.8-mavericks.2 22 0 pass
check transitioning go126-cross 1.26.8-mavericks.2 126-cross 0 pass
check stale-cross go126 1.26.8-mavericks.2 126-cross 1 fail
grep -Fq 'uses transitional line 126-cross, but go126 is absent from the retiring cross products' "$w/stale-cross/default.log"
check scoped-cross go126 1.26.8-mavericks.2 126-cross 0 exempt-with-record
grep -Fq 'line: DECLARED DEVIATION (go126-1.26.8-mavericks.2.pkg)' "$w/scoped-cross/default.log"
check wrong-version go126 1.27.1-mavericks.2 126 1 fail
check missing go126 1.26.8-mavericks.2 '' 1 fail
check scoped go126 1.27.1-mavericks.2 126 0 exempt-with-record
check unlined sdl3 3.0-mavericks.1 '' 0 not-applicable
printf 'PASS: policy-artifact-line\n'
