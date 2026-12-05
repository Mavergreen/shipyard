#!/bin/sh
# platform: host-agnostic
#   usage: toolchain-release-assets.sh RELEASE_JSON CLANG22_APPCAST
#          Reviews the retained GitHub release inventory and its plain Clang appcast offline.
# spec: tests/policy-toolchain-release-assets-test.sh -- require one published Clang package, one universal macOS archive and the matching plain feed.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/../lib/release-enclosure.sh"
blocked() { printf 'toolchain-release-assets: %s\n' "$1" >&2;exit 2; }
[ "$#" = 2 ] || blocked 'use RELEASE_JSON CLANG22_APPCAST'
for input in "$@";do [ -f "$input" ] && [ ! -L "$input" ] || blocked 'select regular retained release and appcast files';done
repo=$(sh "$SELF/../product-name.sh" repo clang22) || blocked 'cannot read the registered Clang repository'
repository=Mavergreen/$repo
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-release-assets.XXXXXX")
trap 'rm -rf "$w"' EXIT
cp "$1" "$w/release.json";cp "$2" "$w/feed.xml"
digest() { sum=$(shasum -a 256 < "$1") || exit 2;printf '%s\n' "${sum%% *}"; }
awk -v source=release -f "$SELF/structured/json-library.awk" -f "$SELF/structured/json.awk" "$w/release.json" > "$w/nodes" &&
 awk -v repository="$repository" -f "$SELF/toolchain-release-assets.awk" "$w/nodes" > "$w/assets" ||
 blocked 'invalid or incomplete metadata for the registered stable Clang release'
tab=$(printf '\t')
IFS="$tab" read -r label release tag < "$w/assets" || exit 2
awk -F '\t' '$1=="asset" && $2=="clang22.xml" {print $3, $4}' "$w/assets" > "$w/feed-identity"
feed_actual=$(digest "$w/feed.xml") || exit 2
feed_expected=
if read -r published_size feed_expected < "$w/feed-identity";then
 feed_size=$(wc -c < "$w/feed.xml" | tr -d '[:space:]')
 [ "$published_size:$feed_expected" = "$feed_size:$feed_actual" ] || blocked 'the supplied appcast does not match the published clang22.xml asset'
fi
status=0
reject() { printf 'toolchain-release-assets: %s\n' "$1" >&2;status=1; }
enclosure=-
if [ -z "$feed_expected" ];then
 reject 'the release does not contain clang22.xml'
else
 sh "$SELF/sparkle-appcast-read.sh" --artifact "$w/feed.xml" > "$w/feed" ||
  blocked 'cannot read the published Clang appcast'
 read -r url length version floor description < "$w/feed" || exit 2
 if [ "$version" != "$tag" ] || ! printf '%s\n' "$url" | shipyard_release_enclosure_url "$repository" "$tag" "$tag";then
  reject 'the appcast must select an enclosure from this exact release'
 else
  enclosure=${url##*/}
 fi
fi
archive=clang22-$tag-macos-universal.tar.gz
pkg_count=0;pkg_match=0;archive_seen=0
while IFS="$tab" read -r kind name size ignored_digest;do
 [ "$kind" = asset ] || continue
 case "$name" in
  clang22-cross.xml|clang22-cross-*|*-native-*.pkg|*-cross-*.pkg|*-arm64-*.pkg|*-x86_64-*.pkg|*-arm64.pkg|*-x86_64.pkg|clang22-*-macos-x86_64.tar.gz|clang22-*-macos-arm64.tar.gz)
   reject "split host asset $name";;
 esac
 case "$name" in
  "$archive") [ "$size" = 0 ] || archive_seen=1;;
  "libcxx22-$tag.pkg");;
  *.pkg)
   pkg_count=$((pkg_count+1))
   [ "$name:$size" != "$enclosure:${length:-}" ] || { [ "$size" = 0 ] || pkg_match=1; };;
 esac
done < "$w/assets"
[ "$archive_seen" = 1 ] || reject "missing universal standalone archive $archive"
[ "$pkg_count" = 1 ] && [ "$pkg_match" = 1 ] || reject 'the plain appcast must select the only Clang package with its published size'
verdict=pass;reason='one plain appcast-bound package and one universal standalone archive';fix=-
if [ "$status" = 1 ];then
 verdict=fail;reason='the published Clang asset set does not match the single-product layout';fix='review the reported split or missing assets'
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tclang22-published-release-assets\nidentity\texecution-authority\tnone\n'
 printf 'identity\trepository\t%s\nidentity\trelease-id\t%s\nidentity\trelease-tag\t%s\n' "$repository" "$release" "$tag"
 printf 'identity\trelease-json-sha256\t%s\nidentity\tappcast-sha256\t%s\nidentity\tenclosure-asset\t%s\n' "$(digest "$w/release.json")" "$feed_actual" "$enclosure"
 printf 'result\ttoolchain-single-product\t%s\tclang22\t%s\t%s\nend\t9\n' "$verdict" "$reason" "$fix"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
