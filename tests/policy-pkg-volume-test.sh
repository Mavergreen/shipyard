#!/bin/sh
# platform: host-agnostic
# spec: scripts/pkg_read.sh -- export complete validated installed volumes through native component and payload readers, preserving modes without executing shipped files.
set -eu
umask 022
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
R="$ROOT/scripts/pkg_read.sh"
_tmp="${TMPDIR:-/tmp}"
W="$(cd -P "$(mktemp -d "${_tmp%/}/pkg-volume.XXXXXX")" && pwd)"; trap 'find "$W" -type d -exec chmod u+rwx {} +;rm -rf "$W"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
same() {
  printf '%s\n' "$2" > "$W/want"
  printf '%s\n' "$3" > "$W/got"
  diff "$W/want" "$W/got" > "$W/diff" || { cat "$W/diff"; fail "$1"; }
}
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
STEVEDORE="$(sh "$ROOT/scripts/fetch_stevedore.sh")"; export STEVEDORE
LC_ALL=C; export LC_ALL

mkdir -p "$W/base/usr/local/mavergreen/.base" "$W/bs" "$W/prod/usr/local/mavergreen/widget/bin" \
  "$W/prod/usr/local/mavergreen/widget/share/a dir" "$W/ps"
echo base > "$W/base/usr/local/mavergreen/.base/x"
printf '#!/bin/sh\nexit 0\n' > "$W/bs/postinstall"
printf '#!/bin/sh\nprintf executed > "%s/payload-ran"\n' "$W" > "$W/prod/usr/local/mavergreen/widget/bin/tool"
chmod 755 "$W/prod/usr/local/mavergreen/widget/bin/tool"
echo doc > "$W/prod/usr/local/mavergreen/widget/share/a dir/read me"
chmod 444 "$W/prod/usr/local/mavergreen/widget/share/a dir/read me"
ln -s bin/tool "$W/prod/usr/local/mavergreen/widget/tool"
ln -s /usr/local/mavergreen/widget/bin/tool "$W/prod/usr/local/mavergreen/widget/absolute"
ln -s 'share/a dir/read me' "$W/prod/usr/local/mavergreen/widget/document"
mkdir "$W/prod/usr/local/mavergreen/widget/readonly"
printf 'read-only directory\n' > "$W/prod/usr/local/mavergreen/widget/readonly/data"
chmod 555 "$W/prod/usr/local/mavergreen/widget/readonly"
cat > "$W/prod/usr/local/mavergreen/widget/mavergreen.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>identifier</key>
	<string>dev.mavergreen.widget</string>
	<key>name</key>
	<string>Widget &amp; Co for Mavericks</string>
	<key>product</key>
	<string>widget</string>
	<key>version</key>
	<string>2.0-mavericks.3</string>
</dict>
</plist>
PL
chmod 644 "$W/prod/usr/local/mavergreen/widget/mavergreen.plist"
printf '#!/bin/sh\nexit 0\n' > "$W/ps/preinstall"; cp "$W/ps/preinstall" "$W/ps/postinstall"
chmod 755 "$W/bs/postinstall" "$W/ps/preinstall" "$W/ps/postinstall"
sh "$ROOT/scripts/build_component_pkg.sh" --root "$W/base" --identifier dev.mavergreen.base --version 1.0.9 \
  --install-location / --scripts "$W/bs" --out "$W/base.pkg" > /dev/null 2>&1 || fail 'build_component_pkg.sh: base'
sh "$ROOT/scripts/build_component_pkg.sh" --root "$W/prod" --identifier dev.mavergreen.widget --version 2.0-mavericks.3 \
  --install-location / --scripts "$W/ps" --out "$W/prod.pkg" > /dev/null 2>&1 || fail 'build_component_pkg.sh: widget'
cat > "$W/dist.xml" <<'DIST'
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <title>Widget for Mavericks</title>
  <allowed-os-versions><os-version min="10.9.5"/></allowed-os-versions>
  <options customize="never" require-scripts="true" hostArchitectures="x86_64,arm64"/>
  <choices-outline><line choice="dev.mavergreen.base"/><line choice="dev.mavergreen.widget"/></choices-outline>
  <choice id="dev.mavergreen.base" visible="false"><pkg-ref id="dev.mavergreen.base"/></choice>
  <choice id="dev.mavergreen.widget" visible="false"><pkg-ref id="dev.mavergreen.widget"/></choice>
  <pkg-ref id="dev.mavergreen.base" version="1.0.9" onConclusion="none">#base.pkg</pkg-ref>
  <pkg-ref id="dev.mavergreen.widget" version="2.0-mavericks.3" onConclusion="none">#prod.pkg</pkg-ref>
</installer-gui-script>
DIST
P="$W/widget-2.0-mavericks.3.pkg"
"$STEVEDORE" product --distribution "$W/dist.xml" --package "$W/base.pkg" --package "$W/prod.pkg" \
  --mtime 1700000000 --out "$P" > /dev/null || fail 'stevedore product'

rc=0; sh "$R" list "$P" > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "list without a component: exit $rc, want 2"
rc=0; sh "$R" frob "$P" > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "an unknown subcommand: exit $rc, want 2"

sh "$R" expand "$P" "$W/x" || fail 'expand failed'
[ -f "$W/x/Distribution" ] && [ -f "$W/x/prod.pkg/Payload" ] || fail "expand left no Distribution or prod.pkg/Payload: $(ls "$W/x")"
rc=0; sh "$R" expand "$P" "$W/x" 2> "$W/err" || rc=$?
[ "$rc" -eq 1 ] && grep -q 'already exists' "$W/err" || fail "expand into an existing DIR: exit $rc, $(cat "$W/err")"

run_volume() {
 name=$1;input=$2;expected=$3;rc=0
 (umask 077;sh "$R" volume "$input" "$W/$name") > "$W/out" 2> "$W/err" || rc=$?
 [ "$rc" = "$expected" ] && [ ! -s "$W/out" ] || { cat "$W/err";fail "$name returned $rc expected $expected"; }
 if [ "$expected" != 0 ];then [ ! -e "$W/$name" ] || fail "$name exposed an invalid volume";fi
}
run_volume product-volume "$P" 0
cmp "$W/prod/usr/local/mavergreen/widget/share/a dir/read me" "$W/product-volume/usr/local/mavergreen/widget/share/a dir/read me" || fail 'product bytes'
[ "$(ls -ld "$W/product-volume/usr/local/mavergreen/widget/bin/tool" | cut -c1-10)" = -rwxr-xr-x ] || fail 'program mode'
[ "$(ls -ld "$W/product-volume/usr/local/mavergreen/widget/share/a dir/read me" | cut -c1-10)" = -r--r--r-- ] || fail 'read-only mode'
[ "$(readlink "$W/product-volume/usr/local/mavergreen/widget/tool")" = bin/tool ] || fail 'leaf symlink target'
[ "$(cat "$W/product-volume/usr/local/mavergreen/.base/x")" = base ] || fail 'second component omitted'
[ "$(readlink "$W/product-volume/usr/local/mavergreen/widget/absolute")" = /usr/local/mavergreen/widget/bin/tool ] || fail 'absolute leaf link'
[ "$(readlink "$W/product-volume/usr/local/mavergreen/widget/document")" = 'share/a dir/read me' ] || fail 'link with spaces'
[ "$(ls -ld "$W/product-volume/usr/local/mavergreen/widget/readonly" | cut -c1-10)" = dr-xr-xr-x ] || fail 'read-only directory mode'
run_volume expanded-volume "$W/x" 0
run_volume flat-volume "$W/prod.pkg" 0
"$STEVEDORE" component --nopayload --identifier dev.mavergreen.script-only --version 1 \
 --install-location / --mtime 1700000000 --scripts "$W/bs" --out "$W/script-only.pkg" > /dev/null
run_volume script-only-volume "$W/script-only.pkg" 0
[ -z "$(find "$W/script-only-volume" -mindepth 1 -print)" ] || fail 'a script-only component installed payload entries'
cp -pR "$W/x" "$W/mixed"
sh "$R" expand "$W/script-only.pkg" "$W/mixed/script-only.pkg"
run_volume mixed-volume "$W/mixed" 0
[ -f "$W/mixed-volume/usr/local/mavergreen/widget/bin/tool" ] || fail 'mixed package lost its payload'
cp -pR "$W/x" "$W/missing-declared"
rm "$W/missing-declared/prod.pkg/Payload"
run_volume missing-declared-volume "$W/missing-declared" 1
cp -pR "$W/mixed" "$W/missing-selected"
rm "$W/missing-selected/script-only.pkg/Scripts/postinstall"
run_volume missing-selected-volume "$W/missing-selected" 1
cp -pR "$W/mixed" "$W/linked-scripts"
mv "$W/linked-scripts/script-only.pkg/Scripts" "$W/script-directory"
ln -s "$W/script-directory" "$W/linked-scripts/script-only.pkg/Scripts"
run_volume linked-scripts-volume "$W/linked-scripts" 1
cp -pR "$W/mixed" "$W/linked-selected"
rm "$W/linked-selected/script-only.pkg/Scripts/postinstall"
ln -s "$W/script-directory/postinstall" "$W/linked-selected/script-only.pkg/Scripts/postinstall"
run_volume linked-selected-volume "$W/linked-selected" 1
mkdir "$W/relocated"
printf 'relocated\n' > "$W/relocated/data"
sh "$ROOT/scripts/build_component_pkg.sh" --root "$W/relocated" --identifier dev.mavergreen.relocated --version 1.0 --install-location /usr/local/mavergreen/relocated --out "$W/relocated.pkg" > "$W/build.log" 2>&1
run_volume relocated-volume "$W/relocated.pkg" 0
[ "$(cat "$W/relocated-volume/usr/local/mavergreen/relocated/data")" = relocated ] || fail 'install-location ignored'
sh "$ROOT/scripts/build_component_pkg.sh" --root "$W/relocated" --identifier dev.mavergreen.left --version 1.0 --install-location /opt/left --out "$W/left.pkg" > "$W/build.log" 2>&1
sh "$ROOT/scripts/build_component_pkg.sh" --root "$W/relocated" --identifier dev.mavergreen.right --version 1.0 --install-location /Applications/right --out "$W/right.pkg" > "$W/build.log" 2>&1
cat > "$W/relocated.xml" <<'DISTRIBUTION'
<installer-gui-script minSpecVersion="1"><options hostArchitectures="x86_64"/>
<choices-outline><line choice="dev.mavergreen.left"/><line choice="dev.mavergreen.right"/></choices-outline>
<choice id="dev.mavergreen.left"><pkg-ref id="dev.mavergreen.left"/></choice>
<choice id="dev.mavergreen.right"><pkg-ref id="dev.mavergreen.right"/></choice>
<pkg-ref id="dev.mavergreen.left" version="1.0">#left.pkg</pkg-ref>
<pkg-ref id="dev.mavergreen.right" version="1.0">#right.pkg</pkg-ref>
</installer-gui-script>
DISTRIBUTION
"$STEVEDORE" product --distribution "$W/relocated.xml" --package "$W/left.pkg" --package "$W/right.pkg" --mtime 1700000000 --out "$W/multi-relocated.pkg" > "$W/build.log" 2>&1 || { cat "$W/build.log";fail 'relocated product fixture'; }
run_volume multi-relocated-volume "$W/multi-relocated.pkg" 0
[ "$(cat "$W/multi-relocated-volume/opt/left/data")" = relocated ] && [ "$(cat "$W/multi-relocated-volume/Applications/right/data")" = relocated ] || fail 'one relocated component lost its parents'
printf sentinel > "$W/product-volume/sentinel"
rc=0
sh "$R" volume "$P" "$W/product-volume" > "$W/out" 2> "$W/err" || rc=$?
[ "$rc" = 2 ] && [ "$(cat "$W/product-volume/sentinel")" = sentinel ] || fail 'existing volume overwritten'
run_volume missing-volume "$W/missing.pkg" 1
cp -pR "$W/x" "$W/duplicate"
cp -pR "$W/duplicate/base.pkg" "$W/duplicate/copy.pkg"
run_volume duplicate-volume "$W/duplicate" 1
cp -pR "$W/x" "$W/orphan"
mkdir "$W/orphan/orphan.pkg";cp "$W/orphan/base.pkg/Payload" "$W/orphan/orphan.pkg/Payload"
run_volume orphan-volume "$W/orphan" 1
cp -pR "$W/x" "$W/bad-gzip"
printf 'truncated' > "$W/bad-gzip/prod.pkg/Payload"
run_volume truncated-volume "$W/bad-gzip" 1
cp -pR "$W/x" "$W/overlap"
cp -pR "$W/overlap/prod.pkg" "$W/overlap/another.pkg"
sed 's/dev.mavergreen.widget/dev.mavergreen.another/' "$W/overlap/another.pkg/PackageInfo" > "$W/PackageInfo"
cp "$W/PackageInfo" "$W/overlap/another.pkg/PackageInfo"
run_volume conflicting-volume "$W/overlap" 1
cp -pR "$W/x" "$W/unsafe-location"
sed 's|install-location="/"|install-location="/../escape"|' "$W/unsafe-location/prod.pkg/PackageInfo" > "$W/PackageInfo"
cp "$W/PackageInfo" "$W/unsafe-location/prod.pkg/PackageInfo"
run_volume unsafe-location-volume "$W/unsafe-location" 1
[ ! -e "$W/payload-ran" ] || fail 'payload program executed'
# spec: scripts/lib/pkg-volume.sh -- invalid native payloads cannot write outside the private staged namespace.
mkdir "$W/crafting" "$W/outside"
cpio_program=$(command -v cpio)
craft() {
 name=$1;selection=$2
 cp -pR "$W/x" "$W/$name-input"
 printf '%s\n' "$selection" > "$W/selection"
 (cd "$W/crafting" && "$cpio_program" -o -H odc < "$W/selection") > "$W/payload.cpio" 2> "$W/cpio-error" || fail 'native cpio fixture construction'
 gzip -c "$W/payload.cpio" > "$W/$name-input/prod.pkg/Payload" || fail 'native cpio fixture compression'
}
printf 'malicious traversal bytes\n' > "$W/outside/marker"
craft traversal '../outside/marker'
printf 'outside unchanged\n' > "$W/outside/marker"
run_volume traversal-volume "$W/traversal-input" 1
[ "$(cat "$W/outside/marker")" = 'outside unchanged' ] || fail 'payload traversal wrote outside staging'
ln -s ../outside "$W/crafting/link"
printf 'malicious link bytes\n' > "$W/outside/marker"
selection=$(printf '.\n./link\n./link/marker')
craft link-ancestor "$selection"
printf 'outside unchanged\n' > "$W/outside/marker"
run_volume link-ancestor-volume "$W/link-ancestor-input" 1
[ "$(cat "$W/outside/marker")" = 'outside unchanged' ] || fail 'symlink ancestor wrote outside staging'
mkdir "$W/crafting/link -> .."
ln -s malicious-target "$W/outside/alias"
craft arrow-name 'link -> ../../../outside/alias'
rm "$W/outside/alias";ln -s marker "$W/outside/alias"
run_volume arrow-name-volume "$W/arrow-name-input" 1
[ "$(readlink "$W/outside/alias")" = marker ] || fail 'ambiguous link name wrote outside staging'
mkdir "$W/fault-tools"
printf '%s\n' "$cpio_program" > "$W/fault-tools/real"
cat > "$W/fault-tools/cpio" <<'READER'
#!/bin/sh
case " $* " in
 *' -idm '*)mkdir readonly;printf partial > readonly/partial;chmod 555 readonly;exit 9;;
esac
IFS= read -r program < "${0%/*}/real"
exec "$program" "$@"
READER
chmod 755 "$W/fault-tools/cpio"
PATH="$W/fault-tools:$PATH" run_volume extraction-failure "$P" 1
find "$W" -name '.pkg-volume.*' -type d -print > "$W/pending"
[ ! -s "$W/pending" ] || fail 'failed extraction left private staging behind'
mkdir "$W/locked-volume.pkg-volume-lock"
run_volume locked-volume "$P" 2
[ -d "$W/locked-volume.pkg-volume-lock" ] || fail 'export removed another output reservation'
mkdir "$W/change-tools"
printf '%s\n' "$cpio_program" > "$W/change-tools/real"
cat > "$W/change-tools/cpio" <<'READER'
#!/bin/sh
IFS= read -r program < "${0%/*}/real"
rc=0
"$program" "$@" || rc=$?
[ "$rc" = 0 ] || exit "$rc"
case " $* " in
 *' -idm '*)IFS= read -r input < "${0%/*}/input";printf '\n' >> "$input";;
esac
READER
chmod 755 "$W/change-tools/cpio"
cp -p "$P" "$W/changing.pkg"
printf '%s\n' "$W/changing.pkg" > "$W/change-tools/input"
PATH="$W/change-tools:$PATH" run_volume changing-volume "$W/changing.pkg" 1
cp -pR "$W/x" "$W/changing-expanded"
printf '%s\n' "$W/changing-expanded/prod.pkg/PackageInfo" > "$W/change-tools/input"
PATH="$W/change-tools:$PATH" run_volume changing-expanded-volume "$W/changing-expanded" 1
ln -s "$W/x" "$W/workspace-alias"
TMPDIR="$W/workspace-alias" run_volume recursive-workspace-volume "$W/x" 1
grep -q 'temporary workspace is inside expanded input' "$W/err" || fail 'workspace ownership guard did not reject before copying'
rc=0
sh "$R" volume "$W/x" "$W/x/nested-volume" > "$W/out" 2> "$W/err" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$W/x/nested-volume" ] || fail 'output nested inside package input'
printf 'privileged mode fixture\n' > "$W/crafting/privileged"
chmod 4755 "$W/crafting/privileged"
selection=$(printf '.\n./privileged')
craft privileged "$selection"
mkdir "$W/mode-tools"
printf '%s\n' "$cpio_program" > "$W/mode-tools/real"
cat > "$W/mode-tools/cpio" <<'READER'
#!/bin/sh
case " $* " in *' -idm '*)printf invoked > "${0%/*}/extracted";;esac
IFS= read -r program < "${0%/*}/real"
exec "$program" "$@"
READER
chmod 755 "$W/mode-tools/cpio"
PATH="$W/mode-tools:$PATH" run_volume privileged-volume "$W/privileged-input" 1
[ ! -e "$W/mode-tools/extracted" ] || fail 'unsupported privileged mode reached extraction'
cp -pR "$W/x" "$W/entity-location"
awk '{needle="install-location=\"/\"";at=index($0,needle);if(at)$0=substr($0,1,at-1) "install-location=\"/&#x2e;&#x2e;/escape\"" substr($0,at+length(needle));print}' "$W/entity-location/prod.pkg/PackageInfo" > "$W/PackageInfo"
cp "$W/PackageInfo" "$W/entity-location/prod.pkg/PackageInfo"
run_volume entity-location-volume "$W/entity-location" 1
printf 'PASS: policy-pkg-volume\n'
