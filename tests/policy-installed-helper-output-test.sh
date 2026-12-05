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
observe check
if observe link openssh > "$w/owner-out" 2> "$w/owner-error";then
 echo 'FAIL: another group acquired an owned bare link'
 exit 1
fi
grep -q 'bin/tool is owned by go126' "$w/owner-error"
link_target bin/tool ../go126/bin/tool
rm "$farm/bin/tool"
printf 'unmanaged file\n' > "$farm/bin/tool"
if observe select go go127 > "$w/collision-out" 2> "$w/collision-error";then
 echo 'FAIL: select overwrote a regular file in the link farm'
 exit 1
fi
grep -q 'bin/tool exists and is not a mavergreen link' "$w/collision-error"
[ "$(cat "$farm/bin/tool")" = 'unmanaged file' ]
[ "$(observe select go)" = go126 ]
rm "$farm/bin/tool"
ln -s ../go126/bin/hidden "$farm/bin/tool"
if observe check > "$w/check-out" 2> "$w/check-error";then
 echo 'FAIL: check accepted the wrong link target merely because the owner matched'
 exit 1
fi
grep -q 'bin/tool' "$w/check-error"
if observe link go126 > "$w/collision-out" 2> "$w/collision-error";then
 echo 'FAIL: link overwrote a path whose target was never the declared export'
 exit 1
fi
link_target bin/tool ../go126/bin/hidden
rm "$farm/bin/tool"
ln -s ../go126/bin/tool "$farm/bin/tool"
mkdir -p "$farm/unowned/bin"
printf 'unowned data\n' > "$farm/unowned/bin/tool"
ln -s ../unowned/bin/tool "$farm/bin/unowned"
ln -s ../absent/bin/tool "$farm/bin/dangling"
rm "$farm/bin/tool-127"
mf=$farm/openssh/mavergreen.plist
cp "$mf" "$w/good-openssh"
sed '/<key>product<\/key>/{N;s/<string>openssh<\/string>/<string>wrong<\/string>/;}' "$w/good-openssh" > "$mf"
if observe check > "$w/check-out" 2> "$w/check-error";then
 echo 'FAIL: check accepted manifest and link-farm drift'
 exit 1
fi
for issue in 'openssh.*manifest names product' 'unowned.*has no manifest' 'dangling link bin/dangling' 'missing links.*bin/tool-127';do
 grep -q "$issue" "$w/check-error" || { cat "$w/check-error";exit 1; }
done
[ ! -s "$w/check-out" ]
cp "$w/good-openssh" "$mf"
rm -f "$farm/bin/unowned" "$farm/bin/dangling"
observe link go127
observe check
if [ -x /usr/libexec/PlistBuddy ];then
 # platform: guarded macOS-only call -- this block checks the native PlistBuddy executable before editing the scratch manifest.
 /usr/libexec/PlistBuddy -c 'Add :replaces:/usr/bin/tool string bin/tool' "$mf"
 mkdir -p "$volume/System/Library/CoreServices" "$volume/usr/bin"
 printf '<plist version="1.0"><dict><key>ProductVersion</key><string>10.9.5</string></dict></plist>\n' > "$volume/System/Library/CoreServices/SystemVersion.plist"
 printf 'original system tool\n' > "$volume/usr/bin/tool"
 MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$helper" --root "$volume" system-replace openssh
 rm "$volume/usr/bin/tool"
 printf 'system tool was edited\n' > "$volume/usr/bin/tool"
 if MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$scripts/policy/rules/installed-helper.sh" mavergreen-check --root "$volume" > "$w/drift-out" 2> "$w/drift-error";then
  echo 'FAIL: check accepted a replacement path that no longer belongs to the helper'
  exit 1
 fi
 grep -q '/usr/bin/tool' "$w/drift-error"
 [ ! -s "$w/drift-out" ]
 [ "$(cat "$volume/usr/bin/tool")" = 'system tool was edited' ]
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

# spec: scripts/policy/explain/uninstall-dependents.md -- all packaged-helper refusal cases preserve the target tree and report each dependent once.
product sdk10-9 sdk10-9 '' 1.0-mavericks.1
product clang22 clang22 '' 1.0-mavericks.1
product swift-toolchain swift-toolchain '' 1.0-mavericks.1
product libcxx22 libcxx22 '' 1.0-mavericks.1
ln -s missing "$farm/sdk10-9/own-link"
ln -s /usr/local/mavergreen/sdk10-9/bin/missing "$farm/clang22/volume-link"
ln -s ../sdk10-9/bin/missing "$farm/swift-toolchain/relative-link"
ln -s "$farm/sdk10-9/bin/missing-too" "$farm/swift-toolchain/physical-link"
ln -s ../sdk10-9/bin/another-missing "$farm/var/sdk10-9-alias"
ln -s ../var/sdk10-9-alias "$farm/libcxx22/chained-link"
ln -s cycle-2 "$farm/libcxx22/cycle-1"
ln -s cycle-1 "$farm/libcxx22/cycle-2"
rc=0
PATH="$w/receipt-tools:$PATH" observe uninstall sdk10-9 > "$w/refuse-out" 2> "$w/refuse-error" || rc=$?
[ "$rc" -eq 1 ] && [ ! -s "$w/refuse-out" ] && [ -f "$farm/sdk10-9/mavergreen.plist" ]
for dependent in clang22 swift-toolchain libcxx22;do
 [ "$(grep -c "^sudo mavergreen uninstall $dependent\$" "$w/refuse-error")" -eq 1 ] || {
  echo "FAIL: refusal did not report $dependent exactly once"
  cat "$w/refuse-error"
  exit 1
 }
done
[ "$(grep -c '^sudo mavergreen uninstall ' "$w/refuse-error")" -eq 3 ]
rm "$farm/clang22/volume-link" "$farm/swift-toolchain/relative-link" "$farm/swift-toolchain/physical-link" "$farm/libcxx22/chained-link"
PATH="$w/receipt-tools:$PATH" observe uninstall sdk10-9
[ ! -e "$farm/sdk10-9" ]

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
# spec: scripts/policy/explain/uninstall-hook.md -- the packaged helper runs a real executable in the installed tree with the selected root and inherited streams.
p=$farm/porthole
product porthole porthole '' 1.0-mavericks.1
mkdir -p "$p/libexec/mavergreen" "$farm/var/system-replace/porthole" "$w/outside-hook"
hook=$p/libexec/mavergreen/pre-uninstall
replacement=$farm/var/system-replace/porthole/.replaced
: > "$replacement"
cat > "$hook" <<'HOOK'
#!/usr/bin/awk -f
BEGIN {
 if ((getline input) <= 0) exit 41
 printf "%s|%s|%s\n", ENVIRON["MAVERGREEN_ROOT"], ENVIRON["MAVERGREEN_PRODUCT"], input
 print "hook stderr" > "/dev/stderr"
 exit 42
}
HOOK
chmod 755 "$hook"
rc=0
printf 'hook stdin\n' | PATH="$w/receipt-tools:$PATH" observe uninstall porthole > "$w/hook-out" 2> "$w/hook-error" || rc=$?
[ "$rc" -eq 1 ] && [ -f "$p/mavergreen.plist" ] && [ -f "$replacement" ]
[ "$(cat "$w/hook-out")" = "$volume|porthole|hook stdin" ] || {
 echo 'FAIL: the installed hook did not inherit its shebang, arguments, and stdin'
 cat "$w/hook-error"
 exit 1
}
grep -qx 'hook stderr' "$w/hook-error"
grep -F "$hook" "$w/hook-error" | grep -q 'failed (status 42)'
rm "$replacement"
chmod 644 "$hook"
rc=0
PATH="$w/receipt-tools:$PATH" observe uninstall porthole > "$w/hook-out" 2> "$w/hook-error" || rc=$?
[ "$rc" -eq 1 ] && [ ! -s "$w/hook-out" ] && [ -f "$p/mavergreen.plist" ]
grep -F "$hook" "$w/hook-error" | grep -q 'not executable'
mv "$hook" "$w/outside-hook/pre-uninstall"
chmod 755 "$w/outside-hook/pre-uninstall"
ln -s "$w/outside-hook/pre-uninstall" "$hook"
rc=0
PATH="$w/receipt-tools:$PATH" observe uninstall porthole > "$w/hook-out" 2> "$w/hook-error" || rc=$?
[ "$rc" -eq 1 ] && [ ! -s "$w/hook-out" ] && [ -f "$p/mavergreen.plist" ]
grep -F "$hook" "$w/hook-error" | grep -q 'it is a symlink'
rm "$hook"
rmdir "$p/libexec/mavergreen"
ln -s "$w/outside-hook" "$p/libexec/mavergreen"
rc=0
PATH="$w/receipt-tools:$PATH" observe uninstall porthole > "$w/hook-out" 2> "$w/hook-error" || rc=$?
[ "$rc" -eq 1 ] && [ ! -s "$w/hook-out" ] && [ -f "$p/mavergreen.plist" ]
grep -F "$hook" "$w/hook-error" | grep -q 'parent directory resolves outside'
rm "$p/libexec/mavergreen"
mkdir "$p/libexec/mavergreen"
printf '#!/bin/sh\nexit 130\n' > "$hook"
chmod 755 "$hook"
rc=0
PATH="$w/receipt-tools:$PATH" observe uninstall porthole > "$w/hook-out" 2> "$w/hook-error" || rc=$?
[ "$rc" -eq 130 ] && [ -f "$p/mavergreen.plist" ]
grep -F "$hook" "$w/hook-error" | grep -q 'cancelled (status 130)'
# spec: scripts/policy/explain/uninstall-hook.md -- background shell jobs inherit ignored SIGINT, so reset it before exercising a terminal-style process-group interrupt.
if command -v perl >/dev/null 2>&1;then
 printf '#!/bin/sh\nkill -INT 0\nsleep 5\n' > "$hook"
 rc=0
 PATH="$w/receipt-tools:$PATH" STEVEDORE="$sd" MAVERGREEN_PLISTBUDDY="$w/no-plistbuddy" \
  perl -e 'setpgrp(0, 0) or die "isolating hook process group: $!\n"; $SIG{INT} = "DEFAULT"; exec @ARGV' sh "$scripts/policy/rules/installed-helper.sh" \
  mavergreen-uninstall --root "$volume" porthole > "$w/hook-out" 2> "$w/hook-error" || rc=$?
 if [ "$rc" -le 128 ] || [ ! -f "$p/mavergreen.plist" ] \
  || ! grep -F "$hook" "$w/hook-error" | grep -q 'cancelled';then
  echo "FAIL: process-group SIGINT returned $rc without cancelling uninstall"
  cat "$w/hook-out" "$w/hook-error"
  exit 1
 fi
fi
printf '#!/bin/sh\nexit 0\n' > "$hook"
PATH="$w/receipt-tools:$PATH" observe uninstall porthole
[ ! -e "$p" ]
# platform: PlistBuddy and the 10.9 replacement path are measured on a macOS scratch volume.
# spec: scripts/policy/explain/uninstall-restore-first.md -- a restore failure leaves the complete installed product available for a retry.
if [ -x /usr/libexec/PlistBuddy ];then
 cp "$w/good-openssh" "$mf"
 # platform: guarded macOS-only call -- this block checks the native PlistBuddy executable before editing the scratch manifest.
 /usr/libexec/PlistBuddy -c 'Add :replaces:/usr/bin/tool string bin/tool' "$mf"
 # platform: guarded macOS-only call -- this block checks the native PlistBuddy executable before editing the scratch manifest.
 /usr/libexec/PlistBuddy -c 'Add :outside:0 string etc/openssh-fixture' "$mf"
 mkdir -p "$volume/etc" "$farm/var/openssh"
 printf 'outside artifact\n' > "$volume/etc/openssh-fixture"
 printf 'installed state\n' > "$farm/var/openssh/state"
 saved=$farm/var/system-replace/openssh/usr/bin/tool
 installed_uninstall() {
  PATH="$w/receipt-tools:$PATH" MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy \
   sh "$scripts/policy/rules/installed-helper.sh" mavergreen-uninstall --root "$volume" openssh
 }
 rc=0
 installed_uninstall > "$w/restore-out" 2> "$w/restore-error" || rc=$?
 [ "$rc" -eq 1 ] && [ -f "$mf" ] && [ -f "$saved" ] && [ -f "$farm/var/openssh/state" ]
 [ "$(cat "$volume/etc/openssh-fixture")" = 'outside artifact' ]
 [ "$(cat "$volume/usr/bin/tool")" = 'system tool was edited' ]
 grep -q 'system-restore failed.*fix it, then retry' "$w/restore-error"
 rm "$volume/usr/bin/tool"
 installed_uninstall
 [ "$(cat "$volume/usr/bin/tool")" = 'original system tool' ]
 [ ! -e "$mf" ] && [ ! -e "$saved" ] && [ ! -e "$farm/var/openssh" ] && [ ! -e "$volume/etc/openssh-fixture" ]
fi
# platform: macOS PlistBuddy reads the exact replacement dictionary and only a temporary volume is passed to the installed helper.
# spec: scripts/policy/explain/system-restore-no-clobber.md -- keep state on drift even when there was nothing to back up, and reject a link resolving outside the selected volume.
if [ -x /usr/libexec/PlistBuddy ];then
 product avxemu avxemu '' 1.0-mavericks.1
 restore_manifest=$farm/avxemu/mavergreen.plist
 # platform: guarded macOS-only call -- this block checks the native PlistBuddy executable before editing the scratch manifest.
 /usr/libexec/PlistBuddy -c 'Add :replaces:/usr/bin/restore-empty string bin/tool' \
  -c 'Add :replaces:/usr/bin/restore-saved string bin/tool' "$restore_manifest"
 mkdir -p "$volume/usr/bin"
 printf 'saved tool\n' > "$volume/usr/bin/restore-saved"
 MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$helper" --root "$volume" system-replace avxemu
 restore() {
  MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$scripts/policy/rules/installed-helper.sh" \
   mavergreen-system-restore --root "$volume" avxemu
 }
 backup=$farm/var/system-replace/avxemu
 mv "$volume/usr/bin" "$volume/usr/bin-aside"
 mkdir "$w/outside-system-bin"
 ln -s "$w/outside-system-bin" "$volume/usr/bin"
 if restore > "$w/restore-out" 2> "$w/restore-error";then
  echo 'FAIL: system-restore wrote through a parent outside the selected volume'
  exit 1
 fi
 [ -f "$backup/.replaced" ]
 [ -f "$backup/usr/bin/restore-saved" ]
 [ ! -e "$w/outside-system-bin/restore-saved" ]
 grep -q 'outside.*volume' "$w/restore-error"
 rm "$volume/usr/bin"
 mv "$volume/usr/bin-aside" "$volume/usr/bin"
 rm "$volume/usr/bin/restore-empty"
 printf 'foreign tool\n' > "$volume/usr/bin/restore-empty"
 if restore > "$w/restore-out" 2> "$w/restore-error";then
  echo 'FAIL: system-restore accepted drift where the original was absent'
  exit 1
 fi
 [ "$(cat "$volume/usr/bin/restore-empty")" = 'foreign tool' ]
 [ "$(cat "$volume/usr/bin/restore-saved")" = 'saved tool' ]
 [ -f "$backup/.replaced" ]
 grep -q '/usr/bin/restore-empty' "$w/restore-error"
 rm "$volume/usr/bin/restore-empty"
 restore
 [ ! -e "$backup" ]
 [ "$(cat "$volume/usr/bin/restore-saved")" = 'saved tool' ]
 restore
fi

# platform: native PlistBuddy on a temporary volume handles the separate System Replace package.
# spec: scripts/policy/explain/system-replace-validated.md -- even an otherwise valid first mapping cannot make a later escaping mapping mutate the tree.
if [ -x /usr/libexec/PlistBuddy ];then
 product prospero prospero '' 1.0-mavericks.1 --replaces /usr/bin/replace-a=bin/tool --replaces /usr/bin/replace-z=bin/escaped
 product_path=$farm/prospero
 prospero_manifest=$product_path/mavergreen.plist
 printf 'unrelated file\n' > "$w/escaped-tool"
 ln -s "$w/escaped-tool" "$product_path/bin/escaped"
 printf 'original a\n' > "$volume/usr/bin/replace-a"
 printf 'original z\n' > "$volume/usr/bin/replace-z"
 system_replace() {
  MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$scripts/policy/rules/installed-helper.sh" \
   mavergreen-system-replace --root "$volume" prospero
 }
 if system_replace > "$w/replace-out" 2> "$w/replace-error";then
  echo 'FAIL: system-replace accepted a tree link whose destination is outside the product'
  exit 1
 fi
 grep -q 'bin/escaped.*outside' "$w/replace-error"
 [ "$(cat "$volume/usr/bin/replace-a")" = 'original a' ]
 [ "$(cat "$volume/usr/bin/replace-z")" = 'original z' ]
 [ ! -e "$farm/var/system-replace/prospero" ]
 rm "$product_path/bin/escaped"
 ln -s tool "$product_path/bin/escaped"
 # platform: guarded macOS-only call -- this block checks the native PlistBuddy executable before editing the scratch manifest.
 /usr/libexec/PlistBuddy -c 'Add :replaces:/usr/bin/replace-invalid integer 1' "$prospero_manifest"
 if system_replace > "$w/replace-out" 2> "$w/replace-error";then
  echo 'FAIL: system-replace accepted a non-string mapping'
  exit 1
 fi
 grep -q 'cannot read.*replaces dictionary' "$w/replace-error"
 [ "$(cat "$volume/usr/bin/replace-a")" = 'original a' ]
 # platform: guarded macOS-only call -- this block checks the native PlistBuddy executable before editing the scratch manifest.
 /usr/libexec/PlistBuddy -c 'Delete :replaces:/usr/bin/replace-invalid' "$prospero_manifest"
 mv "$volume/usr/bin/replace-z" "$w/replace-original-z"
 mkfifo "$volume/usr/bin/replace-z"
 if system_replace > "$w/replace-out" 2> "$w/replace-error";then
  echo 'FAIL: system-replace accepted a non-file system destination'
  exit 1
 fi
 grep -q 'replace-z.*unsupported type' "$w/replace-error"
 [ "$(cat "$volume/usr/bin/replace-a")" = 'original a' ]
 [ -p "$volume/usr/bin/replace-z" ]
 rm "$volume/usr/bin/replace-z"
 mv "$w/replace-original-z" "$volume/usr/bin/replace-z"
 # spec: scripts/policy/explain/system-replace-target.md -- execute the actual payload-free component's postinstall against its declared target.
 mkdir -p "$w/product-only/usr/local/mavergreen/prospero/bin"
 cp "$product_path/bin/tool" "$w/product-only/usr/local/mavergreen/prospero/bin/tool"
 sh "$scripts/stage_product.sh" --stage "$w/product-only" --product prospero --name Prospero \
  --version 1.0-mavericks.1 --replaces /usr/bin/replace-a=bin/tool --scripts-out "$w/product-install-scripts"
 if grep -q 'system-replace' "$w/product-install-scripts/preinstall" "$w/product-install-scripts/postinstall";then
  echo 'FAIL: normal product install scripts call system replacement'
  exit 1
 fi
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/package-system-replace.sh" --product prospero \
  --title 'Prospero System Replace' --version 1.0-mavericks.1 --base-version "$base_version" --out "$w/system-replace.pkg"
 sh "$scripts/pkg_read.sh" expand "$w/system-replace.pkg" "$w/system-replace"
 replacement_component=$w/system-replace/system-replace.pkg
 [ ! -e "$replacement_component/Payload" ]
 [ ! -e "$replacement_component/Bom" ]
 post=$replacement_component/Scripts/postinstall
 [ -x "$post" ]
 invoke_replace() {
  MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$post" "$w/system-replace.pkg" "$volume/" "$volume/"
 }
 mv "$prospero_manifest" "$w/prospero-manifest"
 if invoke_replace > "$w/replace-out" 2> "$w/replace-error";then
  echo 'FAIL: installed System Replace component accepted a missing product'
  exit 1
 fi
 grep -q 'prospero is not installed' "$w/replace-error"
 mv "$w/prospero-manifest" "$prospero_manifest"
 os=$volume/System/Library/CoreServices/SystemVersion.plist
 cp "$os" "$w/system-version"
 sed 's/10[.]9[.]5/15.1/' "$w/system-version" > "$os"
 if invoke_replace > "$w/replace-out" 2> "$w/replace-error";then
  echo 'FAIL: installed System Replace component accepted a modern target'
  exit 1
 fi
 grep -q '10.9-only.*15.1' "$w/replace-error"
 [ "$(cat "$volume/usr/bin/replace-a")" = 'original a' ]
 [ "$(cat "$w/escaped-tool")" = 'unrelated file' ]
 cp "$w/system-version" "$os"
 invoke_replace
 [ "$(readlink "$volume/usr/bin/replace-a")" = /usr/local/mavergreen/prospero/bin/tool ]
 [ "$(readlink "$volume/usr/bin/replace-z")" = /usr/local/mavergreen/prospero/bin/escaped ]
 [ "$(cat "$farm/var/system-replace/prospero/usr/bin/replace-a")" = 'original a' ]
 [ "$(cat "$farm/var/system-replace/prospero/usr/bin/replace-z")" = 'original z' ]
 MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$scripts/policy/rules/installed-helper.sh" \
  mavergreen-system-restore --root "$volume" prospero
fi

# spec: scripts/policy/explain/uninstall-complete.md -- a failed unlink and receipt operation must leave later cleanup steps running on the explicit scratch volume.
product fd fixture-cleanup 1 1.0-mavericks.1 --generated etc/cleanup-output --generated etc/never-created --generated Library/LaunchAgents/dev.mavergreen.fixture.plist
product rg fixture-cleanup 2 1.0-mavericks.1
observe link fd
observe link rg
mkdir -p "$volume/etc" "$farm/var/fd" "$w/cleanup-tools" "$volume/Library/LaunchAgents"
printf 'fixture job\n' > "$volume/Library/LaunchAgents/dev.mavergreen.fixture.plist"
printf 'generated output\n' > "$volume/etc/cleanup-output"
printf 'private state\n' > "$farm/var/fd/state"
FIXTURE_UNLINK_FAILURE=$farm/bin/tool-1
FIXTURE_RECEIPT_LOG=$w/cleanup-receipts
export FIXTURE_UNLINK_FAILURE FIXTURE_RECEIPT_LOG
cat > "$w/cleanup-tools/rm" <<'REMOVE'
#!/bin/sh
[ "${2:-}" != "$FIXTURE_UNLINK_FAILURE" ] || exit 1
exec /bin/rm "$@"
REMOVE
cat > "$w/cleanup-tools/pkgutil" <<'RECEIPTS'
#!/bin/sh
[ "$1" = --volume ] && [ "$2" = "$FIXTURE_RECEIPT_VOLUME" ] || exit 1
case "$3" in
 --pkgs) printf '%s\n' dev.mavergreen.fd dev.mavergreen.fd.part-2 dev.mavergreen.fd.part-13 dev.mavergreen.fdx.part-2 dev.mavergreen.fd.part-2.extra dev.mavergreen.fd.part-0 dev.mavergreen.fd.part-1 dev.mavergreen.fd.part-02 ;;
 --forget) printf '%s\n' "$4" >> "$FIXTURE_RECEIPT_LOG"; [ "$4" != dev.mavergreen.fd.part-2 ] ;;
 *) exit 1 ;;
esac
RECEIPTS
FIXTURE_LAUNCH_LOG=$w/cleanup-launchctl
export FIXTURE_LAUNCH_LOG
cat > "$w/cleanup-tools/launchctl" <<'LAUNCH'
#!/bin/sh
printf '%s\n' "$*" >> "$FIXTURE_LAUNCH_LOG"
LAUNCH
chmod 755 "$w/cleanup-tools/rm" "$w/cleanup-tools/pkgutil" "$w/cleanup-tools/launchctl"
rc=0
PATH="$w/cleanup-tools:$PATH" observe uninstall fd > "$w/cleanup-out" 2> "$w/cleanup-error" || rc=$?
if [ "$rc" -ne 1 ] || [ -e "$farm/fd" ] || [ -e "$farm/var/fd" ] || [ -e "$volume/etc/cleanup-output" ];then
 echo "FAIL: uninstall returned $rc without completing later cleanup"
 cat "$w/cleanup-error"
 exit 1
fi
[ ! -e "$FIXTURE_LAUNCH_LOG" ] && [ ! -e "$volume/Library/LaunchAgents/dev.mavergreen.fixture.plist" ] \
 || { echo 'FAIL: nonboot uninstall did not remove its job without contacting launchctl';exit 1; }
[ ! -L "$farm/sbin/tool-admin-1" ]
[ ! -L "$farm/share/man/man1/tool-1.1.gz" ]
[ "$(observe select fixture-cleanup)" = rg ]
link_target bin/tool ../rg/bin/tool
grep -Fq "$FIXTURE_UNLINK_FAILURE" "$w/cleanup-error"
grep -q 'could not forget.*dev.mavergreen.fd.part-2' "$w/cleanup-error"
printf '%s\n' dev.mavergreen.fd dev.mavergreen.fd.part-2 dev.mavergreen.fd.part-13 > "$w/expected-receipts"
cmp -s "$w/expected-receipts" "$FIXTURE_RECEIPT_LOG" || {
 echo 'FAIL: uninstall must only forget the product receipt and its canonical parts numbered from two'
 cat "$FIXTURE_RECEIPT_LOG"
 exit 1
}
# spec: scripts/policy/explain/slim-exclusions.md -- the installed helper measures candidate paths and keeps both signed app and framework bundles intact.
product ed25519 ed25519 '' 1.0-mavericks.1 \
 --slim-host 'bin/*' --slim-host 'demo.app/Extras/*' --slim-host 'demo.framework/Resources/*'
slim_product=$farm/ed25519
mkdir -p "$slim_product/demo.app/Contents/_CodeSignature" "$slim_product/demo.app/Extras" \
 "$slim_product/demo.framework/Versions/A/_CodeSignature" "$slim_product/demo.framework/Resources" "$slim_product/lib"
: > "$slim_product/demo.app/Contents/signature"
ln -s ../signature "$slim_product/demo.app/Contents/_CodeSignature/CodeResources"
: > "$slim_product/demo.framework/Versions/A/_CodeSignature/CodeResources"
{
 printf '\317\372\355\376\014\000\000\001'
 printf '\000\000\000\000\002\000\000\000'
 printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
} > "$w/thin-arm64"
for path in bin/runtime bin/shared demo.app/Extras/tool demo.framework/Resources/tool lib/target.dylib;do
 cp "$w/thin-arm64" "$slim_product/$path"
done
ln "$slim_product/bin/shared" "$slim_product/bin/shared-link"
printf '!<arch>\n' > "$slim_product/bin/archive"
printf 'not a Mach-O\n' > "$slim_product/bin/text"
printf '\317\372\355\376\014\000\000\001' > "$slim_product/bin/truncated"
FIXTURE_SLIM_MARKER=$farm/var/mavergreen/slimmed/ed25519
FIXTURE_SLIM_PAYLOAD=$slim_product/bin/runtime
export FIXTURE_SLIM_MARKER FIXTURE_SLIM_PAYLOAD
[ "$(MAVERGREEN_HOST_ARCH=x86_64 observe slim status)" = 'slim: on, the default on an x86_64 Mac' ]
[ "$(MAVERGREEN_HOST_ARCH=arm64 observe slim status)" = 'slim: off, the default on an arm64 Mac' ]
rc=0; MAVERGREEN_HOST_ARCH=x86_64 observe slim on extra > "$w/slim-out" 2> "$w/slim-error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$farm/var/mavergreen/slim" ]
mkdir -p "$FIXTURE_SLIM_MARKER" "$w/slim-tools"
if MAVERGREEN_HOST_ARCH=x86_64 observe slim apply ed25519 > "$w/slim-out" 2> "$w/slim-error";then
 echo 'FAIL: slim succeeded with an unwritable marker'
 exit 1
fi
cmp -s "$w/thin-arm64" "$FIXTURE_SLIM_PAYLOAD"
rmdir "$FIXTURE_SLIM_MARKER"
cat > "$w/slim-tools/rm" <<'REMOVE'
#!/bin/sh
if [ "${2:-}" = "$FIXTURE_SLIM_PAYLOAD" ];then
 [ "$(cat "$FIXTURE_SLIM_MARKER")" = x86_64 ] || exit 1
fi
exec /bin/rm "$@"
REMOVE
chmod 755 "$w/slim-tools/rm"
PATH="$w/slim-tools:$PATH" MAVERGREEN_HOST_ARCH=x86_64 observe slim apply ed25519 > "$w/slim-out"
[ ! -e "$slim_product/bin/runtime" ]
for path in bin/shared bin/shared-link demo.app/Extras/tool demo.framework/Resources/tool lib/target.dylib;do
 cmp -s "$w/thin-arm64" "$slim_product/$path" || { echo "FAIL: slim changed protected $path";exit 1; }
done
[ "$(cat "$slim_product/bin/archive")" = '!<arch>' ]
[ "$(cat "$slim_product/bin/text")" = 'not a Mach-O' ]
[ "$(wc -c < "$slim_product/bin/truncated" | tr -d ' ')" -eq 8 ]
MAVERGREEN_HOST_ARCH=x86_64 observe slim off > "$w/slim-out"
grep -qF 'reinstall these to restore their other slices: ed25519' "$w/slim-out"
[ "$(MAVERGREEN_HOST_ARCH=x86_64 observe slim status)" = 'slim: off, set with mavergreen slim off' ]
[ ! -e "$FIXTURE_SLIM_PAYLOAD" ]
cp "$w/thin-arm64" "$FIXTURE_SLIM_PAYLOAD"
MAVERGREEN_HOST_ARCH=x86_64 observe slim on > "$w/slim-out"
[ "$(MAVERGREEN_HOST_ARCH=arm64 observe slim status)" = 'slim: on, set with mavergreen slim on' ]
[ ! -e "$FIXTURE_SLIM_PAYLOAD" ]

# spec: scripts/policy/explain/helper-root-safe.md -- alternate-volume operations cannot publish farm links or selection state into a different volume.
product tailscale tailscale '' 1.0-mavericks.1
rm -rf "$farm/tailscale/bin" "$farm/tailscale/sbin" "$farm/tailscale/share"
mkdir "$farm/tailscale/bin"
printf 'fixture tool\n' > "$farm/tailscale/bin/fixture-tail"
mv "$farm/bin" "$farm/inside-bin"
mkdir "$w/outside-farm"
ln -s "$w/outside-farm" "$farm/bin"
if observe link tailscale > "$w/root-link-out" 2> "$w/root-link-error";then
 echo 'FAIL: link followed a farm parent outside the selected volume'
 exit 1
fi
grep -q 'bin/fixture-tail.*outside' "$w/root-link-error"
[ ! -e "$w/outside-farm/fixture-tail" ] && [ ! -L "$w/outside-farm/fixture-tail" ] && [ "$(observe select tailscale)" = '' ]
rm "$farm/bin"
mv "$farm/inside-bin" "$farm/bin"
selection_dir=$farm/var/mavergreen/selections
mv "$selection_dir" "$w/selections"
mkdir "$w/outside-selection"
ln -s "$w/outside-selection" "$selection_dir"
if observe select tailscale tailscale > "$w/root-select-out" 2> "$w/root-select-error";then
 echo 'FAIL: select followed its state parent outside the selected volume'
 exit 1
fi
grep -q 'selection.*outside' "$w/root-select-error"
[ ! -e "$w/outside-selection/tailscale" ]
rm "$selection_dir"
mv "$w/selections" "$selection_dir"
link_target bin/tool ../rg/bin/tool
rm "$FIXTURE_SLIM_MARKER"
printf 'untouched settings\n' > "$w/foreign-slim-state"
ln -s "$w/foreign-slim-state" "$FIXTURE_SLIM_MARKER"
cp "$w/thin-arm64" "$FIXTURE_SLIM_PAYLOAD"
if MAVERGREEN_HOST_ARCH=x86_64 observe slim apply ed25519 > "$w/root-slim-out" 2> "$w/root-slim-error";then
 echo 'FAIL: slim wrote through an unowned state symlink'
 exit 1
fi
grep -q 'slim marker.*symlink' "$w/root-slim-error"
[ "$(cat "$w/foreign-slim-state")" = 'untouched settings' ]
cmp -s "$w/thin-arm64" "$FIXTURE_SLIM_PAYLOAD"
# spec: scripts/policy/explain/link-farm.md -- the production package tree and installed base expose only the family launchers, including from non-login shells.
printf '/usr/local/mavergreen/bin\n/usr/local/mavergreen/sbin\n' | cmp -s - "$volume/etc/paths.d/mavergreen"
printf '/usr/local/mavergreen/share/man\n' | cmp -s - "$volume/etc/manpaths.d/mavergreen"
prefix=$w/shipyard-prefix
modules=$prefix/share/cmake/MavericksShipyard
mkdir -p "$prefix/bin" "$modules/scripts/policy" "$farm/cmake/bin"
cp "$scripts/policy/build-root-default.sh" "$modules/scripts/policy/"
cp "$scripts/shipyard-check-launcher.sh" "$prefix/bin/shipyard-check"
chmod 755 "$prefix/bin/shipyard-check"
printf 'set(MavericksShipyard_FOUND TRUE)\n' > "$modules/MavericksShipyardConfig.cmake"
printf '  "toolchainFile": "/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/MavericksToolchain.cmake"\n' > "$modules/mavericks-presets.json"
for tool in cmake ctest cpack;do
 cp "$scripts/shipyard-launcher.sh" "$prefix/bin/shipyard-$tool"
 chmod 755 "$prefix/bin/shipyard-$tool"
 ln -s "shipyard-$tool" "$prefix/bin/$tool"
 cat > "$farm/cmake/bin/$tool" <<'SIBLING'
#!/bin/sh
# platform: host-agnostic
printf '%s %s %s\n' "${0##*/}" "$1" "${CMAKE_PREFIX_PATH:-}"
SIBLING
 chmod 755 "$farm/cmake/bin/$tool"
done
sh "$scripts/package-pkg.sh" --shipyard-prefix "$prefix" --version 1.2-mavericks.1 --tree-only "$farm/shipyard" > "$w/shipyard-pkg.out" 2> "$w/shipyard-pkg.err" ||
 { cat "$w/shipyard-pkg.out" "$w/shipyard-pkg.err";exit 1; }
observe link shipyard
observe link shipyard
for tool in cmake ctest cpack;do
 link_target "bin/shipyard-$tool" "../shipyard/bin/shipyard-$tool"
 [ "$(readlink "$farm/shipyard/bin/$tool")" = "shipyard-$tool" ]
 [ ! -e "$farm/bin/$tool" ] && [ ! -L "$farm/bin/$tool" ]
done
[ "$(env -i PATH=/usr/bin:/bin SHIPYARD_LAUNCHER_HOST=mac CMAKE_PREFIX_PATH="$w/developer" \
  "$farm/bin/shipyard-cmake" --version)" = "cmake --version $w/developer:$farm/shipyard" ]
for tool in ctest cpack;do
 [ "$(env -i PATH=/usr/bin:/bin SHIPYARD_LAUNCHER_HOST=mac "$farm/bin/shipyard-$tool" --version)" = "$tool --version " ]
done
GITHUB_ENV="$w/shipyard-env" GITHUB_PATH="$w/shipyard-path" SHIPYARD_LAUNCHER_HOST=mac \
 sh "$scripts/policy/shipyard-install-environment.sh" macos "$farm/shipyard" > "$w/shipyard-ci"
[ "$(cat "$w/shipyard-path")" = "$farm/bin" ]
[ "$(find "$volume/usr/local/bin" -mindepth 1 -maxdepth 1 -print)" = "$helper" ]

printf 'PASS: policy-installed-helper-output\n'
