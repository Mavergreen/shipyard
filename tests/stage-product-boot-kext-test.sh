#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Kexts that load at boot" --
#       stage_product.sh --boot-kext, its generated postinstall and pre-uninstall, against copies of
#       10.9.5 (13F1911)'s AppleKextExcludeList Info.plist; launchctl is a stub
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/policy/rules/stage-product.sh"
REAL="$here/fixtures/kext-sig-exception/AppleKextExcludeList-13F1911.plist"
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || { echo "FAIL: fetch_stevedore.sh failed"; exit 1; }; export STEVEDORE="$SD"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/stage-boot-kext.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
XLREL=System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist
K1=dev.mavergreen.example.bootkext
K2=dev.mavergreen.example.second
kext() {  # $1 = stage, $2 = kext path, $3 = id, $4 = version, $5 = text before the top-level keys (optional)
  mkdir -p "$1/$2/Contents"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n%s\t<key>CFBundleIdentifier</key>\n\t<string>%s</string>\n\t<key>CFBundleVersion</key>\n\t<string>%s</string>\n</dict>\n</plist>\n' \
    "${5:-}" "$3" "$4" > "$1/$2/Contents/Info.plist"
}
stage() {  # $1 = stage dir
  rm -rf "$1"; mkdir -p "$1/usr/local/mavergreen/recaulk/bin"; echo x > "$1/usr/local/mavergreen/recaulk/bin/x"
  kext "$1" Library/Extensions/Boot.kext "$K1" 2611.23.5
  kext "$1" "Library/Filesystems/x y.fs/Contents/Extensions/10.9/Second.kext" "$K2" 1.0.0d1
  kext "$1" Library/Extensions/Library.kext dev.mavergreen.example.library 3.0
}
stubs="$w/stubs"; log="$w/launchctl.log"; mkdir -p "$stubs"
cat > "$stubs/launchctl" <<'LAUNCHCTL'
#!/bin/sh
# platform: host-agnostic
printf '%s listed=%s\n' "$*" "$(grep -c "<key>$FIXTURE_ID</key>" "$FIXTURE_LIST" 2>/dev/null || :)" >> "$FIXTURE_LOG"
[ "$1" != stop ] || [ "${FIXTURE_RESTART_FAIL:-}" != yes ]
LAUNCHCTL
FIXTURE_ID=$K1; FIXTURE_LIST=$w/vol/$XLREL; FIXTURE_LOG=$log; export FIXTURE_ID FIXTURE_LIST FIXTURE_LOG
cat > "$stubs/stat" <<'CONSOLE'
#!/bin/sh
# platform: host-agnostic
case "$2" in
  %u) echo 501 ;;
  %Su) echo fixture ;;
  *) exit 1 ;;
esac
CONSOLE
printf '#!/bin/sh\nexit 99\n' > "$stubs/sudo"
chmod 755 "$stubs/launchctl" "$stubs/stat" "$stubs/sudo"
cat > "$w/hook" <<'EOF'
if [ -z "$ROOT" ]; then
  /bin/launchctl load /Library/LaunchDaemons/dev.mavergreen.example.loader.plist
fi
EOF
redirect() {  # $1 = generated postinstall, $2 = volume: every target path and launchctl go to the test's
  sed -e "s#\"\$ROOT/#\"$2/#g" -e "s#/bin/launchctl#$stubs/launchctl#g" \
    -e "s#^MAV_AGENT_PLIST=/Library/#MAV_AGENT_PLIST=$2/Library/#" "$1" > "$1.r"
  grep -q '"$ROOT/' "$1.r" && fail "the redirected postinstall still names a target path through \$ROOT"
  grep -q '/bin/launchctl' "$1.r" && fail "the redirected postinstall still runs the real launchctl"
  return 0
}
volume() {  # $1 = volume dir, $2 = stage
  rm -rf "$1"; mkdir -p "$1/usr/local/bin" "$(dirname "$1/$XLREL")"
  cp -R "$2/." "$1/"
  printf '#!/bin/sh\nexit 0\n' > "$1/usr/local/bin/mavergreen"; chmod +x "$1/usr/local/bin/mavergreen"
  cp "$REAL" "$1/$XLREL"
}
entry() { grep -A1 "<key>$1</key>" "$w/vol/$XLREL" | sed -n 2p; }

echo "== staging"
st="$w/stage"; stage "$st"
LX="$st/usr/local/mavergreen/recaulk/libexec/mavergreen"
mkdir -p "$LX"; printf '#!/bin/sh\n# platform: host-agnostic\necho product-hook "$MAVERGREEN_ROOT" >> "%s"\n' "$w/hook.log" > "$LX/pre-uninstall"
chmod +x "$LX/pre-uninstall"
sh "$S" --stage "$st" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr" \
  --postinstall-hook "$w/hook" --boot-kext "$K1" --boot-kext "$K2" || fail "staging with --boot-kext must succeed"
cmp -s "$LX/kext-sig-exception" "$here/../scripts/kext_sig_exception.sh" || fail "the tool is staged into the product's libexec"
[ -x "$LX/kext-sig-exception" ] && [ -x "$LX/pre-uninstall" ] || fail "the tool and the pre-uninstall hook are executable"
grep -q product-hook "$LX/pre-uninstall.product" || fail "the product's own pre-uninstall hook is kept as pre-uninstall.product"
sh -n "$w/scr/postinstall" && sh -n "$LX/pre-uninstall" || fail "the generated scripts are valid sh"
sh "$S" --stage "$st" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr" \
  --postinstall-hook "$w/hook" --boot-kext "$K1" --boot-kext "$K2" || fail "staging again must succeed"
grep -q product-hook "$LX/pre-uninstall.product" || fail "staging again keeps the product's own hook"
grep -q 'kext-sig-exception" remove' "$LX/pre-uninstall" || fail "staging again leaves the generated hook in place"
n_kx="$(grep -n kext-sig-exception "$w/scr/postinstall" | head -1 | cut -d: -f1)"
n_hook="$(grep -n dev.mavergreen.example.loader "$w/scr/postinstall" | cut -d: -f1)"
[ "$n_kx" -lt "$n_hook" ] || fail "the exception and the kextd restart come before the postinstall hook"
grep -q dev.mavergreen.example.library "$w/scr/postinstall" "$LX/pre-uninstall" && fail "an undeclared kext is listed"

echo "== refusals"
r="$w/refused"
for a in "--boot-kext dev.mavergreen.absent" "--boot-kext bad<id" "--boot-kext $K1 --boot-kext $K1" "--boot-kext"; do
  stage "$r"
  # platform: $a is split on purpose, into its options
  if sh "$S" --stage "$r" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr-r" $a 2>/dev/null; then
    fail "accepted: $a"
  fi
done
stage "$r"; kext "$r" Library/Extensions/Twin.kext "$K1" 1.0
sh "$S" --stage "$r" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr-r" --boot-kext "$K1" 2>/dev/null \
  && fail "two kexts with one id must be refused"
stage "$r"; kext "$r" Library/Extensions/Boot.kext "$K1" 2611.23.5 "$(printf '\t<key>IOKitPersonalities</key>\n\t<dict>\n\t\t<key>CFBundleVersion</key>\n\t\t<string>9.9</string>\n\t</dict>\n')"
sh "$S" --stage "$r" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr-r" --boot-kext "$K1" 2>"$w/err" \
  && fail "a kext whose first CFBundleVersion is not its own must be refused: the postinstall would list the wrong version"
grep -q CFBundleVersion "$w/err" || fail "the refusal names CFBundleVersion: $(cat "$w/err")"
stage "$r"; mkdir -p "$r/usr/local/mavergreen/recaulk/libexec/mavergreen"
: > "$r/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall"; : > "$r/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall.product"
sh "$S" --stage "$r" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr-r" --boot-kext "$K1" 2>/dev/null \
  && fail "a staged pre-uninstall.product beside a product pre-uninstall must be refused"

echo "== postinstall to another volume"
V="$w/vol"; volume "$V" "$st"; : > "$log"
sed -e "s#/bin/launchctl#$stubs/launchctl#g" "$w/scr/postinstall" > "$w/post-other"
grep -q /bin/launchctl "$w/post-other" && fail "the test must stub launchctl"
sh "$w/post-other" /x.pkg "$V/" "$V/" || fail "the postinstall must succeed"
[ "$(entry "$K1")" = "$(printf '\t\t<string>2611.23.5</string>')" ] || fail "$K1 is listed at its installed CFBundleVersion, 2611.23.5: $(entry "$K1")"
[ "$(entry "$K2")" = "$(printf '\t\t<string>1.0.0d1</string>')" ] || fail "$K2 is listed at its installed CFBundleVersion, 1.0.0d1: $(entry "$K2")"
[ ! -s "$log" ] || fail "an install to another volume never restarts kextd or loads a job: $(cat "$log")"
[ "$(($(wc -l < "$V/$XLREL") - $(wc -l < "$REAL")))" = 4 ] || fail "only the two declared ids are added"
sh "$w/post-other" /x.pkg "$V/" "$V/" || fail "a second postinstall must succeed"
[ "$(grep -c "<key>$K1</key>" "$V/$XLREL")" = 1 ] || fail "a reinstall lists $K1 once"
kext "$V" Library/Extensions/Boot.kext "$K1" 2612.1.1
sh "$w/post-other" /x.pkg "$V/" "$V/" || fail "an upgrade's postinstall must succeed"
[ "$(entry "$K1")" = "$(printf '\t\t<string>2612.1.1</string>')" ] || fail "an upgrade lists the new installed version: $(entry "$K1")"

echo "== pre-uninstall"
: > "$w/hook.log"
MAVERGREEN_ROOT="$V/" "$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall" || fail "the pre-uninstall hook must succeed"
cmp -s "$V/$XLREL" "$REAL" || fail "the pre-uninstall hook restores Apple's file byte for byte"
grep -qx "product-hook $V/" "$w/hook.log" || fail "the product's own hook runs: $(cat "$w/hook.log")"
MAVERGREEN_ROOT="$V/" "$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall" || fail "the pre-uninstall hook succeeds with no entry"
cmp -s "$V/$XLREL" "$REAL" || fail "a pre-uninstall with no entry changes nothing"
sh "$w/post-other" /x.pkg "$V/" "$V/" || fail "reinstalling must succeed"
cp "$V/$XLREL" "$w/listed"
printf '#!/bin/sh\nexit 3\n' > "$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall.product"
rc=0; MAVERGREEN_ROOT="$V/" "$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall" || rc=$?
[ "$rc" = 3 ] || fail "a failing product hook's status stops the uninstall; got $rc"
cmp -s "$V/$XLREL" "$w/listed" || fail "a stopped uninstall leaves the entries in place"
rm "$V/$XLREL"
rm "$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall.product"
MAVERGREEN_ROOT="$V/" "$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall" || fail "a volume with no exclude list is not a failure"

echo "== packaged helper uninstall"
scripts="$here/../scripts"
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build-base-component.sh" --version 4.12.3 --out "$w/base.pkg" > "$w/base-build" 2>&1 ||
  fail "cannot build base: $(cat "$w/base-build")"
sh "$scripts/pkg_read.sh" expand "$w/base.pkg" "$w/base-expanded"
sh "$scripts/pkg_read.sh" volume "$w/base.pkg" "$w/base-volume"
sh "$w/base-expanded/Scripts/postinstall" "$w/base.pkg" "$w/base-volume/" "$w/base-volume/"
FIXTURE_RECEIPT_VOLUME=$V; export FIXTURE_RECEIPT_VOLUME
cat > "$stubs/pkgutil" <<'RECEIPTS'
#!/bin/sh
# platform: host-agnostic
[ "$#" = 3 ] && [ "$1" = --volume ] && [ "$2" = "$FIXTURE_RECEIPT_VOLUME" ] && [ "$3" = --pkgs ]
RECEIPTS
chmod 755 "$stubs/pkgutil"
uninstall_boot_kext() {
  PATH="$stubs:$PATH" MAVERGREEN_PLISTBUDDY="$w/no-plistbuddy" \
    sh "$scripts/policy/rules/installed-helper.sh" mavergreen-uninstall --root "$V" recaulk
}
prepare_packaged_uninstall() {
  volume "$V" "$st"
  sh "$w/post-other" /x.pkg "$V/" "$V/"
  cp "$w/base-volume/usr/local/bin/mavergreen" "$V/usr/local/bin/mavergreen"
}
prepare_packaged_uninstall
cp "$V/$XLREL" "$w/listed"
product_hook="$V/usr/local/mavergreen/recaulk/libexec/mavergreen/pre-uninstall.product"
printf '#!/bin/sh\nexit 3\n' > "$product_hook"
rc=0; uninstall_boot_kext > "$w/uninstall.out" 2> "$w/uninstall.err" || rc=$?
[ "$rc" = 3 ] && grep -q 'failed (status 3)' "$w/uninstall.err" ||
  fail "the packaged helper preserves the product hook failure: status $rc: $(cat "$w/uninstall.err")"
cmp -s "$V/$XLREL" "$w/listed" || fail "a failed packaged uninstall leaves both entries"
[ -f "$product_hook" ] || fail "a failed packaged uninstall keeps the staged product"
cat > "$product_hook" <<'PRODUCT_HOOK'
#!/bin/sh
# platform: host-agnostic
cmp -s "$MAVERGREEN_ROOT/$FIXTURE_XLREL" "$FIXTURE_LISTED"
PRODUCT_HOOK
FIXTURE_XLREL=$XLREL; FIXTURE_LISTED=$w/listed; export FIXTURE_XLREL FIXTURE_LISTED
uninstall_boot_kext > "$w/uninstall.out" 2> "$w/uninstall.err" ||
  fail "the packaged helper runs the product hook before restoring Apple's list: $(cat "$w/uninstall.out" "$w/uninstall.err")"
cmp -s "$V/$XLREL" "$REAL" || fail "packaged uninstall restores unrelated bytes exactly"
[ ! -e "$V/usr/local/mavergreen/recaulk" ] || fail "packaged uninstall removes the product"
prepare_packaged_uninstall
mkdir "$w/outside-extensions"
mv "$V/System/Library/Extensions/AppleKextExcludeList.kext" "$w/outside-extensions/"
rmdir "$V/System/Library/Extensions"
ln -s "$w/outside-extensions" "$V/System/Library/Extensions"
uninstall_boot_kext > "$w/uninstall.out" 2> "$w/uninstall.err" ||
  fail "packaged uninstall continues when Apple's list is outside the target: $(cat "$w/uninstall.out" "$w/uninstall.err")"
cmp -s "$V/$XLREL" "$w/listed" || fail "packaged uninstall must leave the outside Apple plist unchanged"
grep -q 'plist parent resolves outside' "$w/uninstall.err" || fail "a redirected Apple plist is diagnosed"

echo "== a volume with no exclude list"
volume "$V" "$st"; rm "$V/$XLREL"; : > "$log"
redirect "$w/scr/postinstall" "$V"
PATH="$stubs:$PATH" sh "$w/scr/postinstall.r" /x.pkg / / 2>"$w/err" || fail "a volume with no exclude list is not a failure"
[ -s "$w/err" ] && fail "a volume with no exclude list is quiet: $(cat "$w/err")"
[ "$(grep -c kextd "$log" || :)" = 0 ] || fail "with nothing listed, kextd is not restarted: $(cat "$log")"

echo "== postinstall to the boot volume"
app="$w/recaulk-updater.app"
mkdir -p "$app/Contents/MacOS"
printf '#!/bin/sh\nexit 0\n' > "$app/Contents/MacOS/recaulk-updater"
chmod 755 "$app/Contents/MacOS/recaulk-updater"
cat > "$app/Contents/Info.plist" <<'APP'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.mavergreen.recaulk.updater</string>
<key>SUFeedURL</key><string>https://github.com/Mavergreen/recaulk/releases/latest/download/recaulk.xml</string>
</dict></plist>
APP
sh "$S" --stage "$st" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr-app" \
  --updater-app "$app" --postinstall-hook "$w/hook" --boot-kext "$K1" --boot-kext "$K2"
volume "$V" "$st"; : > "$log"
redirect "$w/scr-app/postinstall" "$V"
cat > "$V/usr/local/bin/mavergreen" <<'HELPER'
#!/bin/sh
# platform: host-agnostic
printf '%s listed=%s\n' "$3" "$(grep -c "<key>$FIXTURE_ID</key>" "$FIXTURE_LIST" 2>/dev/null || :)" >> "$FIXTURE_LOG"
HELPER
PATH="$stubs:$PATH" sh "$w/scr-app/postinstall.r" /x.pkg / / || fail "the boot-volume postinstall must succeed"
[ "$(entry "$K1")" = "$(printf '\t\t<string>2611.23.5</string>')" ] || fail "the boot volume lists $K1 at 2611.23.5: $(entry "$K1")"
[ "$(sed -n '1p' "$log")" = 'link listed=0' ] || fail "link completes before the list is edited: $(cat "$log")"
[ "$(sed -n '3p' "$log")" = 'stop com.apple.kextd listed=1' ] || fail "kextd restarts after the entry is written: $(cat "$log")"
[ "$(sed -n '4p' "$log")" = "bootstrap gui/501 $V/Library/LaunchAgents/dev.mavergreen.recaulk-updatecheck.plist listed=1" ] ||
  fail "the updater agent loads after the restart: $(cat "$log")"
[ "$(sed -n '5p' "$log")" = 'load /Library/LaunchDaemons/dev.mavergreen.example.loader.plist listed=1' ] ||
  fail "the postinstall hook loads its daemon after the restart: $(cat "$log")"
volume "$V" "$st"; : > "$log"
PATH="$stubs:$PATH" FIXTURE_RESTART_FAIL=yes sh "$w/scr-app/postinstall.r" /x.pkg / / 2>"$w/err" ||
  fail "a failed kextd restart must allow install to proceed"
grep -q 'kexts load from the next boot' "$w/err" || fail "restart refusal reports the next-boot fallback"
grep -qF 'load /Library/LaunchDaemons/dev.mavergreen.example.loader.plist listed=1' "$log" ||
  fail "postinstall hook still runs when restart fails"
volume "$V" "$st"; printf '<?xml version="1.0"?>\n<plist version="1.0"><dict/></plist>\n' > "$V/$XLREL"; : > "$log"
PATH="$stubs:$PATH" sh "$w/scr/postinstall.r" /x.pkg / / 2>"$w/err" || fail "a refused exclude list does not fail the install"
grep -q "kext-dev-mode" "$w/err" || fail "a refused exclude list is reported: $(cat "$w/err")"
[ "$(grep -c kextd "$log" || :)" = 0 ] || fail "with nothing listed, kextd is not restarted: $(cat "$log")"

echo "PASS: stage-product-boot-kext"
