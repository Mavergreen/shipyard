#!/bin/sh
# platform: host-agnostic
# usage: historical-package-version.sh --root ROOT --evidence DIR --tag PRODUCT_TAG --shipyard-ref REF --out NEW_REPORT
# spec: scripts/policy/explain/historical-rebuild-pin.md -- recover the reviewed product jobs' original Shipyard packaging versions from verified release bytes.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
P=$(CDPATH='' cd "$(dirname "$0")" && pwd -P);S=$P/..
[ "$#" = 10 ] && [ "$1" = --root ] && [ "$3" = --evidence ] && [ "$5" = --tag ] &&
 [ "$7" = --shipyard-ref ] && [ "$9" = --out ] || exit 2
root=$2; evidence=$4; tag=$6; requested=$8;out=${10}
[ -d "$root" ] && [ -d "$evidence" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P);evidence=$(CDPATH='' cd "$evidence" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*|"$evidence/"*)exit 2;;esac
printf '%s\n' "$tag" | awk '/^[0-9]+[.][0-9]+([.][0-9]+)?-mavericks[.][1-9][0-9]*$/ {n++} END{exit !(NR==1 && n==1)}' || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/historical-package-version.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
. "$S/mavericks_fetch.sh"
sha() {
 shasum -a 256 < "$1" > "$w/hash" || return 2
 read -r digest unused < "$w/hash" || return 2
 printf '%s\n' "$digest"
}
copy() {
 [ -f "$evidence/$1" ] && [ ! -L "$evidence/$1" ] && cp "$evidence/$1" "$w/$1"
}
published() {
 role=$1;repository=$2;release_tag=$3;commit=$4;asset=$5
 for kind in release ref;do
  copy "$role-$kind.json" &&
   sh "$P/structured/read.sh" read-json "$w/$role-$kind.json" --out "$w/$role-$kind" || return 2
 done
 awk -v repository="$repository" -v tag="$release_tag" -v expected="$commit" -v asset="$asset" \
  -f "$P/historical-package-release.awk" "$w/$role-release" "$w/$role-ref" > "$w/$role" || return 2
 IFS="$tab" read -r release_id released_revision sums_sha asset_sha < "$w/$role" || return 2
 copy "$role-SHA256SUMS" && copy "$asset" || return 2
 [ "$(sha "$w/$role-SHA256SUMS")" = "$sums_sha" ] &&
 [ "$(shipyard_checksum_entry "$w/$role-SHA256SUMS" "$asset")" = "$asset_sha" ] &&
 [ "$(sha "$w/$asset")" = "$asset_sha" ] || return 2
 sh "$S/pkg_read.sh" facts "$w/$asset" > "$w/$role-facts" || return 2
}
package_version() {
 awk -v id="$2" '
  $1=="component" && $2==id && $3=="version" {component=$4;a++}
  $1=="distribution" && $2=="pkg-ref" && $3==id {distribution=$4;b++}
  END{if(a!=1 || b!=1 || component!=distribution || component=="")exit 2;print component}
 ' "$1"
}
reviewed_file() {
 path=$1;digest=$2
 sh "$P/freeze-input.sh" "$root" "$w/source" "$path" "$w/reviewed" &&
  [ "$(sha "$w/reviewed")" = "$digest" ] && rm "$w/reviewed"
}
measure() {
 case "${STEVEDORE:-}" in /*);;*)return 2;;esac
 [ -f "$STEVEDORE" ] && [ -x "$STEVEDORE" ] && [ ! -L "$STEVEDORE" ] || return 2
 reader_parent=$(CDPATH='' cd "$(dirname "$STEVEDORE")" && pwd -P) || return 2
 case "$reader_parent/" in "$root/"*|"$evidence/"*)return 2;;esac
 revision=$(sh "$P/git-read.sh" "$root" rev-parse --verify HEAD) || return 2
 origin=$(sh "$P/git-read.sh" "$root" github-repository) || return 2
 sh "$P/snapshot.sh" --root "$root" --out "$w/source" &&
  sh "$P/committed-source.sh" --root "$root" --snapshot "$w/source" --revision "$revision" || return 2
 legacy_fetch_sha=
 case "$origin" in
  Mavergreen/swift)
   product=swift-runtime;packaging_scope=reviewed-swift-runtime-packaging
   description='Swift runtime packaging'
   reviewed_file .github/workflows/release.yml e751fa4bcb4fedb0fdd70c890a84eaef74b7efbc3b40821738ac5853f0e48279 &&
    reviewed_file package.sh 30dc85cbf149b35ad8c2d41de2a862f1eefb66892e16092aae2a3fb1efb559cf &&
    reviewed_file msc.sh 31f2236e301c132994151d3c93768c63965c355e91b4b72809e81fd9caf61308 || return 2
   base_sha=57fea05232146710cf078c5df79de975dad5df86f654b243066c4b012c48180b
   floor_sha=a778bcdbc2438078b080a68bf8a61a4f225fa018e6202a2725ef8f6643bd162a;;
  Mavergreen/tailscale)
   product=tailscale;packaging_scope=reviewed-tailscale-macos-packaging
   description='Tailscale macOS packaging'
   reviewed_file .github/workflows/release.yml 1d2b3bdd576d5d503394302338371980322ecb807bd053923993e891090484d9 &&
    reviewed_file cmake/package_pkg.sh b6f899efc4f7128e772bf005359df61a4404accb191c70fab7821f094625dec0 || return 2
   base_sha=4ec6eaedada0ee43e1e292ea99be98bcb53bd56be0ab1f72a426f4737aa2c22d
   floor_sha=0bd0b000d9d018d148e6f94666f44a4df77bdc59228a39173b94d958b797d41c
   legacy_fetch_sha=29fd285cd1a63df47591fdd760ec9528edbb7d2d0581d797652c3d9c71158be6;;
  *)return 2;;
 esac
 published product "$origin" "$tag" "$revision" "$product-$tag.pkg" || return 2
 product_id=$release_id;product_sha=$asset_sha
 [ "$(package_version "$w/product-facts" "dev.mavergreen.$product")" = "$tag" ] || return 2
 version=$(package_version "$w/product-facts" dev.mavergreen.base) || return 2
 printf '%s\n' "$version" | awk '/^[0-9]+[.][0-9]+[.][0-9]+$/ {n++} END{exit !(NR==1 && n==1)}' || return 2
 artifact=mavericks-shipyard-$version.pkg;expected=v$version
 published shipyard Mavergreen/shipyard "$expected" '' "$artifact" || return 2
 [ "$(package_version "$w/shipyard-facts" dev.mavergreen.mavericks-shipyard)" = "$version" ] || return 2
 prefix=./usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard
 set -- "$prefix/MavericksShipyardConfigVersion.cmake" "$prefix/scripts/build-base-component.sh" "$prefix/scripts/set_install_floor.sh"
 [ -z "$legacy_fetch_sha" ] || set -- "$@" "$prefix/scripts/mavericks_fetch.sh"
 sh "$S/pkg_read.sh" payload "$w/$artifact" dev.mavergreen.mavericks-shipyard "$w/readback" "$@" || return 2
 [ "$(sha "$w/readback/$prefix/scripts/build-base-component.sh")" = "$base_sha" ] &&
 [ "$(sha "$w/readback/$prefix/scripts/set_install_floor.sh")" = "$floor_sha" ] &&
 grep -qxF "set(PACKAGE_VERSION \"$version\")" "$w/readback/$prefix/MavericksShipyardConfigVersion.cmake" || return 2
 if [ -n "$legacy_fetch_sha" ];then
  [ "$(sha "$w/readback/$prefix/scripts/mavericks_fetch.sh")" = "$legacy_fetch_sha" ] || return 2
 fi
 sh "$P/snapshot.sh" --root "$root" --out "$w/after" && cmp -s "$w/source" "$w/after" &&
  [ "$(sh "$P/git-read.sh" "$root" rev-parse --verify HEAD)" = "$revision" ] || return 2
 printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$revision" "$product_id" "$product_sha" "$expected" "$released_revision" "$release_id" "$asset_sha"
 [ "$requested" = "$expected" ]
}
tab=$(printf '\t');status=0;packaging_scope=historical-product-packaging
measure > "$w/result" || status=$?
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\t%s\nidentity\texecution-authority\tnone\n' "$packaging_scope"
 case "$status" in
  0|1)
   IFS="$tab" read -r revision product_id product_sha expected shipyard_revision shipyard_id shipyard_sha < "$w/result" || exit 2
   printf 'identity\tproduct-tag\t%s\nidentity\tproduct-revision\t%s\nidentity\tproduct-release-id\t%s\nidentity\tproduct-archive-sha256\t%s\n' "$tag" "$revision" "$product_id" "$product_sha"
   printf 'identity\tshipyard-release\t%s\nidentity\tshipyard-revision\t%s\nidentity\tshipyard-release-id\t%s\nidentity\tshipyard-archive-sha256\t%s\n' "$expected" "$shipyard_revision" "$shipyard_id" "$shipyard_sha"
   if [ "$status" = 0 ];then
    printf 'result\thistorical-rebuild-pin\tpass\t%s\tthe requested ref matches the verified original %s version\t-\n' "$tag" "$description"
   else
    printf 'result\thistorical-rebuild-pin\tfail\t%s\tthe requested ref differs from the verified original packaging version\tselect %s and the recorded Shipyard package digest\n' "$tag" "$expected"
   fi
   printf 'end\t11\n';;
  *)
   status=2
   printf 'result\thistorical-rebuild-pin\tblocked\t%s\tthe reviewed product packaging recipe or published archive receipts are unresolved\tsupply matching product and Shipyard release, tag and package evidence\nend\t3\n' "$tag";;
 esac
} > "$w/report"
sh "$P/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
