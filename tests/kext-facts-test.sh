#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Kexts that load at boot" --
#       kext-facts.sh reads what a pkg's payload and scripts say about kexts
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
KF="$here/../scripts/kext-facts.sh"
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || { echo "FAIL: fetch_stevedore.sh failed"; exit 1; }; export STEVEDORE="$SD"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/kext-facts.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
kext() {  # $1 = kext dir, $2 = id, $3 = extra top-level keys
  mkdir -p "$1/Contents"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n\t<key>CFBundleIdentifier</key>\n\t<string>%s</string>\n\t<key>CFBundleVersion</key>\n\t<string>1.0</string>\n%s</dict>\n</plist>\n' "$2" "${3:-}" > "$1/Contents/Info.plist"
}
P='	<key>IOKitPersonalities</key>
	<dict>
		<key>x</key>
		<dict/>
	</dict>
'
C='	<key>OSBundleCompatibleVersion</key>
	<string>1.0</string>
'
st="$w/stage"
mkdir -p "$st/usr/local/mavergreen/recaulk/bin"; echo x > "$st/usr/local/mavergreen/recaulk/bin/x"
kext "$st/Library/Extensions/Boot.kext" dev.mavergreen.p.boot "$P"
kext "$st/Library/Extensions/KPI.kext" dev.mavergreen.p.kpi "$C"
kext "$st/Library/Extensions/Both.kext" dev.mavergreen.p.both "$C$P"
kext "$st/Library/Extensions/Plain Name.kext" dev.mavergreen.p.plain
kext "$st/Library/Extensions/Boot.kext/Contents/PlugIns/Inner.kext" dev.mavergreen.p.inner "$C"
sh "$here/../scripts/stage_product.sh" --stage "$st" --product recaulk --name Recaulk --version 1 --scripts-out "$w/scr" \
  --boot-kext dev.mavergreen.p.boot --boot-kext dev.mavergreen.p.plain >/dev/null || fail "staging must succeed"
out="$(sh "$KF" p.pkg --root "$st" --scripts "$w/scr")" || fail "kext-facts.sh failed"
want='kext p.pkg Library/Extensions/Boot.kext dev.mavergreen.p.boot boot
kext p.pkg Library/Extensions/Boot.kext/Contents/PlugIns/Inner.kext dev.mavergreen.p.inner library
kext p.pkg Library/Extensions/Both.kext dev.mavergreen.p.both boot
kext p.pkg Library/Extensions/KPI.kext dev.mavergreen.p.kpi library
kext p.pkg Library/Extensions/Plain%20Name.kext dev.mavergreen.p.plain boot
kext-script p.pkg preinstall
kext-exception p.pkg dev.mavergreen.p.boot
kext-exception p.pkg dev.mavergreen.p.plain
kext-script p.pkg postinstall'
[ "$out" = "$want" ] || fail "want:
$want
got:
$out"

mkdir -p "$w/hand"
cp "$w/scr/preinstall" "$w/hand/preinstall"
{ sed '$d' "$w/scr/postinstall"
  printf '%s\n' '_kl="$ROOT/System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist"' \
    'sh "$ROOT/usr/local/mavergreen/recaulk/libexec/recaulk/kext-exception.sh" add "$_kl" dev.mavergreen.p.boot 1.0' 'exit 0'
} > "$w/hand/postinstall"
out="$(sh "$KF" p.pkg --scripts "$w/hand")" || fail "kext-facts.sh failed on hand-written scripts"
printf '%s\n' "$out" | grep -qx 'excludelist-script p.pkg postinstall' \
  || fail "a postinstall that edits the exclude list itself is reported: $out"
printf '%s\n' "$out" | grep -q 'excludelist-script p.pkg preinstall' && fail "an untouched preinstall is reported: $out"
printf 'defaults write /System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist OSKextSigExceptionList -dict-add x 1\n' > "$w/hand/preinstall"
sh "$KF" p.pkg --scripts "$w/hand" | grep -qx 'excludelist-script p.pkg preinstall' || fail "a preinstall that edits the exclude list is reported"
out="$(sh "$KF" p.pkg --scripts "$w/scr")"
printf '%s\n' "$out" | grep -q excludelist-script && fail "the generated block alone is not reported: $out"
mkdir "$w/forged"
awk '{print} /^_kl=/ {print "cp \"$ROOT/tmp/altered.plist\" \"$_kl\""}' "$w/scr/postinstall" > "$w/forged/postinstall"
out="$(sh "$KF" p.pkg --root "$st" --scripts "$w/forged")" || fail "cannot scan altered generated block"
printf '%s\n' "$out" | grep -qx 'excludelist-script p.pkg postinstall' || fail "an extra write inside the generated block is reported: $out"
sed '/^unset _kx _kl _kv _kx_added$/,$d' "$w/scr/postinstall" > "$w/forged/postinstall"
out="$(sh "$KF" p.pkg --root "$st" --scripts "$w/forged")" || fail "cannot scan truncated generated block"
printf '%s\n' "$out" | grep -qx 'excludelist-script p.pkg postinstall' || fail "a truncated generated block is reported: $out"
out="$(sh "$KF" p.pkg --root "" --scripts "")" || fail "empty --root and --scripts are no work"
[ -z "$out" ] || fail "empty --root and --scripts emit nothing: $out"

mkdir -p "$w/dist" "$w/repo"
"$STEVEDORE" component --root "$st" --identifier dev.mavergreen.recaulk --version 1.0-mavericks.1 --install-location / \
  --mtime 1700000000 --scripts "$w/scr" --out "$w/dist/p.pkg" > /dev/null || fail "stevedore could not build the pkg"
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/repo" 2>"$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep '^kext' > "$w/kfacts" || :
printf '%s\n' "$want" | cmp -s - "$w/kfacts" || fail "artifact-facts.sh carries kext-facts.sh's facts from a real pkg: $(cat "$w/kfacts")"
# spec: scripts/policy/explain/kext-exception-exact.md -- measure the generated exception set from an actual package even when metadata marks a dependency-only kext.
scripts="$here/../scripts"
version=1.0-mavericks.1
SOURCE_DATE_EPOCH=1700000000;export SOURCE_DATE_EPOCH
cat > "$w/repo/INGREDIENTS.md" <<'INGREDIENTS'
## Conformance deviations

- no-standalone:recaulk: an installer fixture contains only kext metadata.
- install-path:Library/Extensions/*: the fixture reads boot kext metadata from the installed path.
INGREDIENTS
for scenario in exact dependency forged helper-copy;do
 mkdir "$w/dist-$scenario"
 set -- --boot-kext dev.mavergreen.p.boot --boot-kext dev.mavergreen.p.plain --boot-kext dev.mavergreen.p.both
 [ "$scenario" != dependency ] || set -- "$@" --boot-kext dev.mavergreen.p.kpi
 sh "$scripts/stage_product.sh" --stage "$st" --product recaulk --name Recaulk --version "$version" --scripts-out "$w/scr" "$@"
 case "$scenario" in
  forged)
   awk '{print} /^_kl=/ {print "cp \"$ROOT/tmp/altered.plist\" \"$_kl\""}' "$w/scr/postinstall" > "$w/forged/postinstall"
   cat "$w/forged/postinstall" > "$w/scr/postinstall";;
  helper-copy)
   printf '\n# fixture modified the packaged helper bytes\n' >> "$st/usr/local/mavergreen/recaulk/libexec/mavergreen/kext-sig-exception";;
 esac
 sh "$scripts/build_component_pkg.sh" --root "$st" --identifier dev.mavergreen.recaulk --version "$version" \
  --install-location / --scripts "$w/scr" --out "$w/recaulk-$scenario.pkg" > "$w/build.log" 2>&1 ||
  fail "$(cat "$w/build.log")"
 sh "$scripts/set_install_floor.sh" --identifier dev.mavergreen.recaulk --title Recaulk --base-version 4.12.3 \
  --component "$w/recaulk-$scenario.pkg" --out "$w/dist-$scenario/recaulk-$version.pkg" >> "$w/build.log" 2>&1 ||
  fail "$(cat "$w/build.log")"
 # spec: scripts/product-names -- the synthetic package belongs to Recaulk even when Shipyard CI supplies its own repository.
 GITHUB_REPOSITORY=Mavergreen/recaulk sh "$scripts/artifact-facts.sh" "$w/dist-$scenario" "$version" "$w/repo" > "$w/package-facts"
 rc=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$scenario.report" \
  < "$w/package-facts" > "$w/out" 2> "$w/err" || rc=$?
 expected=0; verdict=pass; script_verdict=pass
 case "$scenario" in
  dependency) expected=1;verdict=fail;;
  forged|helper-copy) expected=1;verdict=fail;script_verdict=fail;;
 esac
 [ "$rc" = "$expected" ] || fail "$scenario package returned $rc: $(cat "$w/out" "$w/err")"
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="kext-exception-exact" && $3==verdict {found++} END{exit found!=1}' "$w/$scenario.report" ||
  fail "$scenario package has no typed $verdict: $(cat "$w/$scenario.report")"
 awk -F '\t' -v verdict="$script_verdict" '$1=="result" && $2=="kext-no-bespoke-edit" && $3==verdict {found++} END{exit found!=1}' "$w/$scenario.report" ||
  fail "$scenario package has no typed script $script_verdict: $(cat "$w/$scenario.report")"
done

# spec: scripts/policy/explain/kext-no-bespoke-edit.md -- PackageInfo selects the installed script even when its filename is not postinstall.
sh "$scripts/pkg_read.sh" expand "$w/recaulk-exact.pkg" "$w/alternate"
sed 's#file="\./postinstall"#file="./local-settings"#' "$w/alternate/PackageInfo" > "$w/alternate-info"
mv "$w/alternate/Scripts/postinstall" "$w/alternate/Scripts/local-settings"
printf 'echo OSKextSigExceptionList\n' >> "$w/alternate/Scripts/local-settings"
(cd "$w/alternate/Scripts" && printf '%s\n' './preinstall' './local-settings' | cpio -o -H odc) > "$w/alternate.cpio" 2> "$w/err" || fail "cannot create script archive: $(cat "$w/err")"
gzip -c "$w/alternate.cpio" > "$w/alternate.gz"
mkdir "$w/dist-alternate"
"$STEVEDORE" xar --mtime 1700000000 --out "$w/dist-alternate/recaulk-$version.pkg" \
 none Bom "$w/alternate/Bom" none PackageInfo "$w/alternate-info" \
 none Payload "$w/alternate/Payload" none Scripts "$w/alternate.gz" > /dev/null
sh "$scripts/artifact-facts.sh" "$w/dist-alternate" "$version" "$w/repo" > "$w/alternate-facts"
grep -qx "excludelist-script recaulk-$version.pkg postinstall" "$w/alternate-facts" ||
 fail "a bespoke edit in the actual metadata-selected postinstall is reported: $(cat "$w/alternate-facts")"

mkdir "$w/unexpanded"
cp "$w/alternate-info" "$w/unexpanded/PackageInfo"
cp "$w/alternate.gz" "$w/unexpanded/Scripts"
rc=0; sh "$KF" p.pkg --component "$w/unexpanded" > "$w/unexpanded-out" 2> "$w/err" || rc=$?
[ "$rc" = 1 ] && [ ! -s "$w/unexpanded-out" ] && grep -q 'expected a Stevedore-expanded Scripts directory' "$w/err" ||
 fail "an unexpanded script archive cannot supply a verdict: $(cat "$w/unexpanded-out" "$w/err")"

for alias in directory member parent;do
 mkdir "$w/linked-$alias"
 case "$alias" in
  directory)
   cp "$w/alternate-info" "$w/linked-$alias/PackageInfo"
   ln -s "$w/alternate/Scripts" "$w/linked-$alias/Scripts";;
  member)
   cp "$w/alternate-info" "$w/linked-$alias/PackageInfo"
   mkdir "$w/linked-$alias/Scripts"
   cp "$w/alternate/Scripts/preinstall" "$w/linked-$alias/Scripts/preinstall"
   ln -s "$w/alternate/Scripts/local-settings" "$w/linked-$alias/Scripts/local-settings";;
  parent)
   sed 's#\./local-settings#./nested/local-settings#' "$w/alternate-info" > "$w/linked-$alias/PackageInfo"
   mkdir "$w/linked-$alias/Scripts"
   cp "$w/alternate/Scripts/preinstall" "$w/linked-$alias/Scripts/preinstall"
   ln -s "$w/alternate/Scripts" "$w/linked-$alias/Scripts/nested";;
 esac
 rc=0; sh "$KF" p.pkg --component "$w/linked-$alias" > "$w/linked-out" 2> "$w/err" || rc=$?
 [ "$rc" = 1 ] || fail "the linked $alias supplied a package script verdict: $(cat "$w/linked-out" "$w/err")"
 ! grep -q '^kext-script p.pkg postinstall' "$w/linked-out" || fail "the linked $alias supplied postinstall evidence"
done

echo "PASS: kext-facts"
