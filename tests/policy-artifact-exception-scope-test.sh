#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/exception-scoped.md -- a mirrored package's exception does not excuse an independently built sibling.
set -eu
unset GITHUB_REPOSITORY
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-exception-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/dist"
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
make_package() {
  product=$1; version=$2; asset=$3
  stage=$w/stage-$product-$version
  mkdir -p "$stage/root/usr/local/mavergreen/$product/bin"
  printf 'package fixture\n' > "$stage/root/usr/local/mavergreen/$product/bin/$product"
  sh "$scripts/stage_product.sh" --stage "$stage/root" --product "$product" --name Fixture --version "$version" --scripts-out "$stage/scripts"
  sh "$scripts/build_component_pkg.sh" --root "$stage/root" --identifier "dev.mavergreen.$product" --version "$version" \
   --install-location / --scripts "$stage/scripts" --out "$stage/component.pkg" > "$stage/build.log" 2>&1 ||
   { cat "$stage/build.log";exit 1; }
  sh "$scripts/set_install_floor.sh" --identifier "dev.mavergreen.$product" --title Fixture --base-version 4.12.3 \
   --component "$stage/component.pkg" --out "$w/dist/$asset" >> "$stage/build.log" 2>&1 ||
   { cat "$stage/build.log";exit 1; }
}
old=1.0-mavericks.1
current=1.0-mavericks.2
make_package fd "$old" upstream-mirrored.pkg
make_package rg "$old" native-sibling.pkg

write_ingredients() {
  {
    printf '## Conformance deviations\n\n%s\n' "$1"
    printf '%s\n' '- no-standalone:fd: package-only fixture.' '- no-standalone:rg: package-only fixture.'
  } > "$w/INGREDIENTS.md"
}

write_ingredients '- version: use the old version for every archive'
if sh "$scripts/artifact-facts.sh" "$w/dist" "$current" "$w" > "$w/facts" 2> "$w/error";then
  echo 'FAIL: an unscoped artifact exception completed fact production'
  exit 1
fi
grep -qF 'version needs a meaningful subject scope' "$w/error"
grep -q '^abort cannot read conformance deviations' "$w/facts"

write_ingredients '- version:upstream-*.pkg: the upstream package is mirrored verbatim.'
sh "$scripts/artifact-facts.sh" "$w/dist" "$current" "$w" > "$w/facts"
rc=0; sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/sibling.report" < "$w/facts" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && grep -q 'version: native-sibling.pkg says version' "$w/error"
grep -q 'version: DECLARED DEVIATION (upstream-mirrored.pkg)' "$w/out"
rm "$w/dist/native-sibling.pkg"
sh "$scripts/artifact-facts.sh" "$w/dist" "$current" "$w" > "$w/facts"
sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/exact.report" < "$w/facts" > "$w/out" 2> "$w/error" ||
  { cat "$w/out" "$w/error";exit 1; }
awk -F '\t' '$1=="result" && $2=="exception-scoped" && $3=="pass" {n++} END{exit n!=1}' "$w/exact.report"
printf 'PASS: policy-artifact-exception-scope\n'
