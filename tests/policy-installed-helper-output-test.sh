#!/bin/sh
# platform: host-agnostic
# spec: scripts/mavergreen.sh -- read the stamped installed version and complete inventory rows from the selected target volume.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/installed-helper-output.XXXXXX")
trap 'rm -rf "$w"' EXIT
sd=$(sh "$scripts/fetch_stevedore.sh")
base_version=4.12.3
volume=$w/volume
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build-base-component.sh" --version "$base_version" --out "$w/base.pkg" > "$w/build-log" 2>&1 ||
 { cat "$w/build-log";exit 1; }
sh "$scripts/pkg_read.sh" expand "$w/base.pkg" "$w/expanded"
sh "$scripts/pkg_read.sh" volume "$w/base.pkg" "$volume"
volume=$(CDPATH='' cd "$volume" && pwd -P)
sh "$w/expanded/Scripts/postinstall" "$w/base.pkg" "$volume/" "$volume/"
helper=$volume/usr/local/bin/mavergreen
[ -x "$helper" ]
mg() { STEVEDORE="$sd" MAVERGREEN_PLISTBUDDY="$w/no-plistbuddy" sh "$helper" --root "$volume" "$@"; }
observe() {
 operation=$1;shift
 STEVEDORE="$sd" MAVERGREEN_PLISTBUDDY="$w/no-plistbuddy" sh "$scripts/policy/rules/installed-helper.sh" "mavergreen-$operation" --root "$volume" "$@"
}
[ "$(observe version)" = "$base_version" ] || { echo 'FAIL: installed helper did not report its package stamp';exit 1; }
[ "$(observe list)" = '' ] || { echo 'FAIL: the base helper produced a product inventory row';exit 1; }
product() {
 short=$1;group=$2;line=$3;version=$4;shift 4
 stage=$(mktemp -d "$w/product-$short.XXXXXX")
 prefix=$stage/usr/local/mavergreen/$short
 mkdir -p "$prefix/share/man/man1" "$prefix/bin" "$prefix/sbin"
 for file in bin/tool bin/hidden sbin/tool-admin sbin/hidden share/man/man1/tool.1.gz share/man/man1/hidden.1.gz;do
  printf 'fixture data\n' > "$prefix/$file"
 done
 sh "$scripts/render-manifest.sh" --stage "$stage" --product "$short" --name Fixture --version "$version" --group "$group" --line "$line" "$@"
 mv "$prefix" "$volume/usr/local/mavergreen/$short"
}
product go126 go 126 1.26.8-mavericks.2 --exclude bin/hidden --exclude sbin/hidden --exclude share/man/man1/hidden.1.gz
product go127 go 127 1.27.1-mavericks.1
product openssh openssh '' 9.9p2-mavericks.4
farm=$volume/usr/local/mavergreen
link_target() { [ "$(readlink "$farm/$1")" = "$2" ]; }
observe link go126
[ "$(observe select go)" = go126 ]
link_target bin/tool ../go126/bin/tool
link_target sbin/tool-admin ../go126/sbin/tool-admin
link_target share/man/man1/tool.1.gz ../../../go126/share/man/man1/tool.1.gz
for path in bin/hidden bin/hidden-126 sbin/hidden sbin/hidden-126 share/man/man1/hidden.1.gz share/man/man1/hidden-126.1.gz;do
 [ ! -e "$farm/$path" ] && [ ! -L "$farm/$path" ] || { echo "FAIL: excluded export $path was linked";exit 1; }
done
observe link go127
[ "$(observe select go)" = go126 ]
link_target bin/tool ../go126/bin/tool
link_target bin/tool-126 ../go126/bin/tool
link_target bin/tool-127 ../go127/bin/tool
link_target share/man/man1/tool-126.1.gz ../../../go126/share/man/man1/tool.1.gz
observe unlink go126
[ "$(observe select go)" = go126 ]
[ ! -L "$farm/bin/tool" ]
observe link go126
observe link go126
link_target bin/tool ../go126/bin/tool
printf '%s\n' 'go126 go 126 1.26.8-mavericks.2 selected' 'go127 go 127 1.27.1-mavericks.1' 'openssh openssh - 9.9p2-mavericks.4' > "$w/expected"
observe list > "$w/list"
cmp -s "$w/expected" "$w/list" || { echo 'FAIL: installed helper changed the ordered list fields';cat "$w/list";exit 1; }
if [ -x /usr/libexec/PlistBuddy ];then
 MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$helper" --root "$volume" list > "$w/native-list"
 cmp -s "$w/expected" "$w/native-list"
fi
observe select go go127
[ "$(observe select go)" = go127 ]
link_target bin/tool ../go127/bin/tool
link_target bin/tool-126 ../go126/bin/tool
link_target bin/tool-127 ../go127/bin/tool
mkdir "$w/receipt-tools"
FIXTURE_RECEIPT_VOLUME=$volume;export FIXTURE_RECEIPT_VOLUME
cat > "$w/receipt-tools/pkgutil" <<'RECEIPTS'
#!/bin/sh
[ "$1" = --volume ] && [ "$2" = "$FIXTURE_RECEIPT_VOLUME" ]
RECEIPTS
chmod 755 "$w/receipt-tools/pkgutil"
PATH="$w/receipt-tools:$PATH" observe uninstall go127
[ "$(observe select go)" = go126 ]
link_target bin/tool ../go126/bin/tool
product go127 go 127 1.27.1-mavericks.1
product go126-cross go 126-cross 1.26.8-mavericks.2
observe link go127
observe link go126-cross
observe select go go127
PATH="$w/receipt-tools:$PATH" observe uninstall go127
[ "$(observe select go)" = '' ]
[ ! -L "$farm/bin/tool" ]
link_target bin/tool-126 ../go126/bin/tool
link_target bin/tool-126-cross ../go126-cross/bin/tool
mf=$volume/usr/local/mavergreen/openssh/mavergreen.plist
sed '/<key>version<\/key>/{N;d;}' "$mf" > "$w/no-version"
cp "$w/no-version" "$mf"
if observe list > "$w/partial" 2> "$w/failure";then
 echo 'FAIL: list accepted an installed manifest without its version'
 exit 1
fi
[ ! -s "$w/partial" ] || { echo 'FAIL: list printed incomplete inventory rows';cat "$w/partial";exit 1; }
grep -q 'openssh.*version' "$w/failure"
printf 'PASS: policy-installed-helper-output\n'
