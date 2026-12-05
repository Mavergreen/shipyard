#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/toolchain-single-product.md -- match the supplied complete release inventory with its real plain appcast and universal standalone asset.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-release-assets-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
check=$here/scripts/policy/toolchain-release-assets.sh
tag=22.1.8-mavericks.37
repository=Mavergreen/clang-22
base=https://github.com/$repository/releases/download/$tag
package=clang22-$tag.pkg
archive=clang22-$tag-macos-universal.tar.gz
hashdummy=sha256:0000000000000000000000000000000000000000000000000000000000000000
feed() {
 cat > "$w/feed.xml" <<XML
<rss xmlns:s="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><item>
<s:shortVersionString>$tag</s:shortVersionString><s:minimumSystemVersion>10.9.5</s:minimumSystemVersion>
<enclosure length="$2" url="$base/$1"/>
</item></channel></rss>
XML
}
asset() {
 printf '{"id":%s,"name":"%s","state":"uploaded","size":%s,"digest":"%s","browser_download_url":"%s/%s"}' \
  "$1" "$2" "$3" "${4:-$hashdummy}" "$base" "$2"
}
release() {
 sum=$(shasum -a 256 < "$w/feed.xml");feed_hash=${sum%% *}
 printf '{"id":123,"tag_name":"%s","draft":false,"prerelease":false,"url":"https://api.github.com/repos/%s/releases/123","html_url":"https://github.com/%s/releases/tag/%s","assets":[' \
  "$tag" "$repository" "$repository" "$tag"
 feed_size=$(wc -c < "$w/feed.xml" | tr -d '[:space:]')
 asset 1001 clang22.xml "$feed_size" "sha256:$feed_hash"
 for row in "$@";do printf ',%s' "$row";done
 printf ']}\n'
}
run() {
 expected=$1;rc=0
 sh "$check" "$w/release.json" "$w/feed.xml" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { cat "$w/out" "$w/error";printf 'FAIL: got %s, expected %s\n' "$rc" "$expected";exit 1; }
 if [ "$expected" != 2 ];then sh "$here/scripts/policy/format.sh" validate "$w/out";fi
}
feed "$package" 42
release "$(asset 1002 "$package" 42)" "$(asset 1003 "$archive" 33)" "$(asset 1004 "libcxx22-$tag.pkg" 22)" \
 "$(asset 1005 "clang22-$tag-linux-x86_64.tar.gz" 21)" > "$w/release.json"
run 0
grep -Fq "$(printf 'result\ttoolchain-single-product\tpass\tclang22')" "$w/out"
cp "$w/release.json" "$w/good.json"
printf '\n' >> "$w/feed.xml"
run 2
grep -Fq 'does not match the published clang22.xml asset' "$w/error"
native=mavericks-clang-22-native-$tag.pkg
cross=mavericks-clang-22-cross-$tag.pkg
feed "$native" 42
release "$(asset 1002 "$native" 42)" "$(asset 1003 "$cross" 33)" "$(asset 1004 clang22-cross.xml 4)" \
 "$(asset 1005 "clang22-$tag-macos-x86_64.tar.gz" 32)" > "$w/release.json"
run 1
grep -Fq "split host asset $cross" "$w/error"
grep -Fq "missing universal standalone archive $archive" "$w/error"
feed "$package" 42
release "$(asset 1002 "$package" 41)" "$(asset 1003 "$archive" 33)" > "$w/release.json"
run 1
grep -Fq 'with its published size' "$w/error"
release "$(asset 1002 "$package" 42)" "$(asset 1003 "$archive" 33)" "$(asset 1004 "$package" 42)" > "$w/release.json"
run 2
sed 's@api.github.com/repos/Mavergreen/clang-22/@api.github.com/repos/Mavergreen/other/@' "$w/good.json" > "$w/release.json"
run 2
printf 'PASS: policy-toolchain-release-assets\n'
