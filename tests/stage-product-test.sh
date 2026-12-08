#!/bin/sh
# platform: macOS-only -- the generated preinstall runs here, and its PlistBuddy text reads the target volume's manifests; run by hand on the maintainer's 10.9 box (tests/maintainer-tests)
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/stage_product.sh"
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || { echo "FAIL: fetch_stevedore.sh failed"; exit 1; }; export STEVEDORE="$SD"
[ -x /usr/libexec/PlistBuddy ] || { echo "no PlistBuddy for the generated preinstall to run under -- skipping"; exit 77; }
w="$(mktemp -d "${TMPDIR:-/tmp}/stage-product.XXXXXX")"; trap 'chmod -R u+w "$w" 2>/dev/null; rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
xplist() {
  _xf="$1"; shift
  { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>\n'
    while [ "$#" -ge 2 ]; do printf '<key>%s</key><string>%s</string>\n' "$1" "$2"; shift 2; done
    printf '</dict></plist>\n'; } > "$_xf"
}
run_with_timeout() {
  _secs="$1"; _rcfile="$2"; shift 2
  "$@" >/dev/null 2>&1 &
  _pid=$!
  _n=0
  while kill -0 "$_pid" 2>/dev/null; do
    _n=$((_n + 1))
    if [ "$_n" -gt "$_secs" ]; then
      kill -TERM "$_pid" 2>/dev/null || true
      sleep 1
      kill -KILL "$_pid" 2>/dev/null || true
      wait "$_pid" 2>/dev/null || true
      return 124
    fi
    sleep 1
  done
  wait "$_pid" 2>/dev/null
  echo $? > "$_rcfile"
  return 0
}
st="$w/stage"; mkdir -p "$st/usr/local/mavergreen/openssh/bin"; echo ssh > "$st/usr/local/mavergreen/openssh/bin/ssh"
printf 'echo post-hook-ran "$ROOT" >> "$ROOT/hook.log"\n' > "$w/hook"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr" --postinstall-hook "$w/hook"
[ -f "$st/usr/local/mavergreen/openssh/mavergreen.plist" ] || fail "the manifest is rendered"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-gen" \
  --generated "Applications/Linux X.app" || fail "stage_product must accept --generated"
[ "$("$SD" plist get "$st/usr/local/mavergreen/openssh/mavergreen.plist" generated:0)" = "Applications/Linux X.app" ] \
  || fail "stage_product passes --generated through to the manifest"

sh -n "$w/scr/preinstall" || fail "generated preinstall must be valid sh"
sh -n "$w/scr/postinstall" || fail "generated postinstall must be valid sh"

V="$w/vol"; mkdir -p "$V/usr/local/mavergreen/openssh/stale" "$V/usr/local/mavergreen/var/openssh"
touch "$V/usr/local/mavergreen/var/openssh/state"
sh "$w/scr/preinstall" /x.pkg "$V/" "$V/" || fail "preinstall must succeed"
[ ! -e "$V/usr/local/mavergreen/openssh" ] || fail "preinstall clears the product tree so an upgrade replaces it wholesale"
[ -f "$V/usr/local/mavergreen/var/openssh/state" ] || fail "preinstall must never touch var/"
cp -R "$st/usr/local/mavergreen/openssh" "$V/usr/local/mavergreen/"
mkdir -p "$V/usr/local/mavergreen/.base/9.9"
sed 's/@MAVERGREEN_VERSION@/9.9/' "$here/../scripts/mavergreen.sh" > "$V/usr/local/mavergreen/.base/9.9/mavergreen"
chmod +x "$V/usr/local/mavergreen/.base/9.9/mavergreen"
sh "$w/scr/postinstall" /x.pkg "$V/" "$V/" || fail "postinstall must succeed with only a staged helper"
[ -L "$V/usr/local/mavergreen/bin/ssh" ] || fail "postinstall links the product"
grep -q post-hook-ran "$V/hook.log" || fail "the product's own postinstall hook runs"
rm -rf "$V/usr/local/mavergreen/.base"
sh "$w/scr/postinstall" /x.pkg "$V/" "$V/" 2>/dev/null && fail "postinstall with no helper at all must fail loudly"
sh "$w/scr/preinstall" /x.pkg >/dev/null 2>&1; [ -d "$V/usr/local/mavergreen/openssh" ] || fail "preinstall with no target volume removes nothing"
mkdir -p "$w/empty"
sh "$S" --stage "$w/empty" --product openssh --name x --version 1 --scripts-out "$w/scr2" 2>/dev/null \
  && fail "a product with nothing staged at all must be refused"
so="$w/outside-only"; mkdir -p "$so/usr/lib/swift"; echo lib > "$so/usr/lib/swift/libswiftCore.dylib"
sh "$S" --stage "$so" --product swift-runtime --name "Swift Runtime" --version 1 --scripts-out "$w/scr-so" \
  || fail "a product whose every file lives where the OS dictates still stages, so its manifest can find them"
[ -f "$so/usr/local/mavergreen/swift-runtime/mavergreen.plist" ] \
  || fail "an outside-only product's manifest sits at its tree root, where the helper and conformance look"
"$SD" plist get "$so/usr/local/mavergreen/swift-runtime/mavergreen.plist" outside:0 2>/dev/null \
  | grep -qx usr/lib/swift/libswiftCore.dylib \
  || fail "an outside-only product's manifest lists its files in outside, so uninstall removes them"
grep -q 'rm -rf "$ROOT/usr/local/mavergreen/openssh"' "$w/scr/preinstall" \
  || fail "the preinstall's destructive path is a literal, never built from a variable that could be empty"

APP="$w/openssh-updater.app"
mkdir -p "$APP/Contents/MacOS"
printf '#!/bin/sh\n' > "$APP/Contents/MacOS/openssh-updater"
chmod +x "$APP/Contents/MacOS/openssh-updater"
xplist "$APP/Contents/Info.plist" CFBundleIdentifier dev.mavergreen.openssh.updater SUFeedURL https://github.com/Mavergreen/openssh/releases/latest/download/openssh.xml
SCRU="$w/scr-updater"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$SCRU" --updater-app "$APP" \
  || fail "stage_product with --updater-app must succeed"
[ -d "$st/Library/Application Support/Mavergreen/openssh-updater.app" ] \
  || fail "the updater lands where the registry puts openssh's"
[ -f "$st/Library/LaunchAgents/dev.mavergreen.openssh-updatecheck.plist" ] \
  || fail "the update-check job carries the registry's label for openssh"
[ "$("$SD" plist get "$st/usr/local/mavergreen/openssh/mavergreen.plist" appcast)" = https://github.com/Mavergreen/openssh/releases/latest/download/openssh.xml ] \
  || fail "a product that stages an updater names the registry's feed in its manifest"
[ -z "$("$SD" plist get "$so/usr/local/mavergreen/swift-runtime/mavergreen.plist" appcast)" ] \
  || fail "a product with no updater has no feed, so its manifest's appcast is empty -- never a URL that 404s"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-hu" --has-updater 2>/dev/null \
  && fail "--has-updater is stage_product's to pass, never a caller's"
for f in --appcast --app-dir --agent-label; do
  rc=0; sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-refused" \
    --updater-app "$APP" "$f" x 2>/dev/null || rc=$?
  [ "$rc" -eq 2 ] || fail "$f is derived from the registry, so passing it is a usage error (exit 2); got $rc"
done
WRONG="$w/wrong/openssh-updater.app"; mkdir -p "$WRONG/Contents/MacOS"
printf '#!/bin/sh\n' > "$WRONG/Contents/MacOS/openssh-updater"
xplist "$WRONG/Contents/Info.plist" CFBundleIdentifier dev.mavergreen.OpenSSHUpdater SUFeedURL https://github.com/Mavergreen/openssh/releases/latest/download/appcast.xml
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-wrong" \
  --updater-app "$WRONG" 2>"$w/err" \
  && fail "an updater built with another bundle id or feed than the registry's must be refused -- the app and its stage would disagree"
grep -q 'dev.mavergreen.openssh.updater' "$w/err" || fail "the refusal names the identity the registry expects: $(cat "$w/err")"
MAVERGREEN_PRODUCT_NAMES="$w/absent-registry" sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 \
  --scripts-out "$w/scr-noreg" --updater-app "$APP" 2>"$w/err" \
  && fail "an unreadable registry must refuse staging an updater"
grep -q "cannot look up openssh in shipyard's registry" "$w/err" && grep -q absent-registry "$w/err" \
  || fail "an unreadable registry is reported as such, with product-name.sh's reason: $(cat "$w/err")"
printf 'openssh dev.mavergreen.openssh Bad_Repo\n' > "$w/badrepo-names"
MAVERGREEN_PRODUCT_NAMES="$w/badrepo-names" sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 \
  --scripts-out "$w/scr-badrepo" --updater-app "$APP" 2>"$w/err" \
  && fail "a registry row with a malformed repo must refuse staging an updater"
grep -q "cannot look up openssh in shipyard's registry" "$w/err" \
  || fail "the feed lookup's failure is reported, not silent: [$(cat "$w/err")]"
ol() { _i=0; while _v="$("$SD" plist get "$1" "outside:$_i" 2>/dev/null)"; do echo "$_v"; _i=$((_i + 1)); done; }
for s in go126 go127; do
  a="$w/lines/$s-updater.app"; mkdir -p "$a/Contents/MacOS"; printf '#!/bin/sh\n' > "$a/Contents/MacOS/$s-updater"
  xplist "$a/Contents/Info.plist" CFBundleIdentifier "$(sh "$here/../scripts/product-name.sh" updater-bundle-id "$s")" SUFeedURL "$(sh "$here/../scripts/product-name.sh" feed "$s")"
  sl="$w/stage-$s"; mkdir -p "$sl/usr/local/mavergreen/$s/bin"; echo go > "$sl/usr/local/mavergreen/$s/bin/go"
  sh "$S" --stage "$sl" --product "$s" --name Go --version 1 --group go --line "${s#go}" \
    --scripts-out "$w/scr-$s" --updater-app "$a" || fail "staging $s with its own updater must succeed"
  ol "$sl/usr/local/mavergreen/$s/mavergreen.plist" > "$w/outside-$s"
done
grep -qx 'Library/Application Support/Mavergreen/go126-updater.app' "$w/outside-go126" \
  || fail "go126's manifest lists its own updater in outside: $(cat "$w/outside-go126")"
[ -z "$(grep -Fxf "$w/outside-go126" "$w/outside-go127")" ] \
  || fail "two lines' manifests share an outside entry, so uninstalling one line would remove the other's updater"
sh -n "$SCRU/preinstall" || fail "generated preinstall (with updater) must be valid sh"
sh -n "$SCRU/postinstall" || fail "generated postinstall (with updater) must be valid sh"
grep -q MAV_AGENT_PLIST "$SCRU/postinstall" \
  || fail "stage_updater's agent-load fragment must land in the postinstall when --updater-app is given"
[ ! -e "$SCRU/.agent-load" ] || fail "the intermediate agent-load snippet must not remain in scripts-out"

sys="$w/sys"; stubs="$w/stubs"; alog="$w/agent.log"
mkdir -p "$sys/Library/LaunchAgents" "$stubs"
: > "$sys/Library/LaunchAgents/dev.mavergreen.openssh-updatecheck.plist"
for c in launchctl sudo; do printf '#!/bin/sh\necho %s "$@" >> "%s"\n' "$c" "$alog" > "$stubs/$c"; done
printf '#!/bin/sh\ncase "$*" in *%%Su*) echo tester ;; *) echo 501 ;; esac\n' > "$stubs/stat"
printf '#!/bin/sh\nexit 0\n' > "$stubs/mavergreen"
chmod +x "$stubs"/*
sed -e "s#/Library/LaunchAgents/#$sys/Library/LaunchAgents/#g" \
    -e "s#^MG=\"\$ROOT/usr/local/bin/mavergreen\"\$#MG=\"$stubs/mavergreen\"#" \
    "$SCRU/postinstall" > "$w/post-redirected"
grep -q "^MAV_AGENT_PLIST=$sys/Library/LaunchAgents/" "$w/post-redirected" \
  || fail "the test must redirect the agent-load's running-system plist path, or it proves nothing"
grep -q "^MG=\"$stubs/mavergreen\"\$" "$w/post-redirected" \
  || fail "the test must stub the helper, or a / install would link on the running system"
Vag="$w/volagent"; mkdir -p "$Vag/Library/LaunchAgents"
: > "$Vag/Library/LaunchAgents/dev.mavergreen.openssh-updatecheck.plist"
: > "$alog"
PATH="$stubs:$PATH" sh "$w/post-redirected" /x.pkg "$Vag/" "$Vag/" || fail "postinstall to another volume must succeed"
[ ! -s "$alog" ] || fail "an install to a volume other than / must never run launchctl or sudo on the running system: $(cat "$alog")"
: > "$alog"
PATH="$stubs:$PATH" sh "$w/post-redirected" /x.pkg / / || fail "postinstall to / must succeed"
grep -q '^launchctl bootstrap gui/501 ' "$alog" \
  || fail "an install to the boot volume loads the update-check agent into the console user's session: [$(cat "$alog")]"

fake="$w/fake"; mkdir -p "$fake"
cp "$S" "$fake/stage_product.sh"
cp "$here/../scripts/product-name.sh" "$here/../scripts/registry-lookup.sh" "$here/../scripts/product-names" "$here/../scripts/fetch_stevedore.sh" "$here/../scripts/stevedore.pin" "$fake/"
mkdir -p "$fake/lib"; cp "$here/../scripts/lib/vercmp.sh" "$fake/lib/"
RM_LOG="$w/rm.log"; export RM_LOG
cat > "$fake/render-manifest.sh" <<'EOF'
#!/bin/sh
: > "$RM_LOG"
for a in "$@"; do printf '%s\n' "$a" >> "$RM_LOG"; done
EOF
RMU_LOG="$w/rmu.log"; export RMU_LOG
cat > "$fake/stage_updater.sh" <<'EOF'
#!/bin/sh
set -eu
: > "$RMU_LOG"
prev=""
for a in "$@"; do
  printf '%s\n' "$a" >> "$RMU_LOG"
  if [ "$prev" = --snippet-out ]; then mkdir -p "$(dirname "$a")"; : > "$a"; fi
  prev="$a"
done
EOF
st2="$w/stage2"; mkdir -p "$st2/usr/local/mavergreen/openssh/bin"; echo ssh > "$st2/usr/local/mavergreen/openssh/bin/ssh"
sh "$fake/stage_product.sh" --stage "$st2" --product openssh \
  --name "Open SSH Suite" --version 1.2.3 --group opengrp --line 9 \
  --exclude "bin/extra one" --exclude "share/man/man1/extra.1" \
  --replaces "/usr/bin/ssh=bin/ssh" --replaces "/usr/bin/scp=bin/scp two" \
  --scripts-out "$w/scr3" \
  --updater-app "$APP" \
  --requires container-tools \
  --preinstall-hook "$w/hook" --postinstall-hook "$w/hook" \
  || fail "stage_product with a stubbed render-manifest/stage_updater must still succeed"
expected="$(printf '%s\n' \
  --stage "$st2" \
  --product openssh \
  --name "Open SSH Suite" \
  --version 1.2.3 \
  --group opengrp \
  --line 9 \
  --exclude "bin/extra one" \
  --exclude "share/man/man1/extra.1" \
  --replaces "/usr/bin/ssh=bin/ssh" \
  --replaces "/usr/bin/scp=bin/scp two" \
  --requires container-tools \
  --has-updater)"
[ "$(cat "$w/rm.log")" = "$expected" ] \
  || fail "every render-manifest option, in order, with repeats and embedded spaces, must reach render-manifest intact: got [$(cat "$w/rm.log")]"
grep -qE -- '--scripts-out|--updater-app|--app-dir|--agent-label|--preinstall-hook|--postinstall-hook' "$w/rm.log" \
  && fail "a stage_product-only option must never reach render-manifest"
grep -qF "$w/scr3" "$w/rm.log" && fail "a stage_product-only option's VALUE must never reach render-manifest either"
grep -qF "Application Support" "$w/rm.log" && fail "the updater's app-dir value must never reach render-manifest"
[ "$(sed -n '/^--product$/{n;p;}' "$w/rmu.log")" = openssh ] \
  || fail "stage_updater is told the product, and derives the rest: got [$(cat "$w/rmu.log")]"

rc1="$w/rc1"
if run_with_timeout 5 "$rc1" sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out; then
  [ "$(cat "$rc1")" = 2 ] || fail "an option missing its value (at the end of the argument list) must exit 2, got $(cat "$rc1" 2>/dev/null)"
else
  fail "an option missing its value at the end of the argument list must exit promptly, not hang"
fi
rc2="$w/rc2"
if run_with_timeout 5 "$rc2" sh "$S" --stage "$st" --product openssh --name --end --version 1 --scripts-out "$w/scrbad2"; then
  [ "$(cat "$rc2")" = 2 ] || fail "an option value literally --end must exit 2, got $(cat "$rc2" 2>/dev/null)"
else
  fail "an option value literally --end must exit promptly, not hang"
fi

hooknonl="$w/hook-no-nl"
printf 'echo hook-no-nl-ran "$ROOT" >> "$ROOT/hook2.log"' > "$hooknonl"
scrnl="$w/scr-nonl"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$scrnl" \
  --preinstall-hook "$hooknonl" --postinstall-hook "$hooknonl" \
  || fail "stage_product must succeed even with a hook lacking a trailing newline"
sh -n "$scrnl/preinstall" || fail "preinstall with a no-trailing-newline hook must still be valid sh"
sh -n "$scrnl/postinstall" || fail "postinstall with a no-trailing-newline hook must still be valid sh"
tail -1 "$scrnl/preinstall" | grep -qx 'exit 0' || fail "preinstall must end with exit 0 on its own line even after a no-trailing-newline hook"
tail -1 "$scrnl/postinstall" | grep -qx 'exit 0' || fail "postinstall must end with exit 0 on its own line even after a no-trailing-newline hook"
Vnl="$w/volnl"; mkdir -p "$Vnl"
sh "$scrnl/preinstall" /x.pkg "$Vnl/" "$Vnl/" || fail "preinstall (no-trailing-newline hook) must still succeed"
grep -q hook-no-nl-ran "$Vnl/hook2.log" || fail "a hook without a trailing newline must still run, not get swallowed into the next line"

Vver="$w/volver"; mkdir -p "$Vver/usr/local/mavergreen"
cp -R "$st/usr/local/mavergreen/openssh" "$Vver/usr/local/mavergreen/"
mkdir -p "$Vver/usr/local/mavergreen/.base/1.0.9" "$Vver/usr/local/mavergreen/.base/1.0.10"
poisonlog="$w/poison.log"
{
  printf '#!/bin/sh\n'
  printf 'echo wrong-version-used >> %s\n' "$poisonlog"
  printf 'exit 1\n'
} > "$Vver/usr/local/mavergreen/.base/1.0.9/mavergreen"
chmod +x "$Vver/usr/local/mavergreen/.base/1.0.9/mavergreen"
sed 's/@MAVERGREEN_VERSION@/1.0.10/' "$here/../scripts/mavergreen.sh" > "$Vver/usr/local/mavergreen/.base/1.0.10/mavergreen"
chmod +x "$Vver/usr/local/mavergreen/.base/1.0.10/mavergreen"
sh "$w/scr/postinstall" /x.pkg "$Vver/" "$Vver/" \
  || fail "postinstall must succeed with only staged helpers present, picking the numerically newest one"
[ ! -f "$poisonlog" ] \
  || fail "postinstall picked the lexically-last staged helper (1.0.9) instead of the numerically newest (1.0.10)"
[ -L "$Vver/usr/local/mavergreen/bin/ssh" ] || fail "postinstall (numeric helper pick) must still link the product"


stg="$w/stage-go"; mkdir -p "$stg/usr/local/mavergreen/go126/bin"; echo go > "$stg/usr/local/mavergreen/go126/bin/go"
sh "$S" --stage "$stg" --product go126 --name "Go 1.26" --version 2 --group go --line 126 --scripts-out "$w/scr-go" \
  || fail "staging a group member must succeed"
Vup="$w/volup"; MGup="$Vup/usr/local/mavergreen"; mkdir -p "$Vup/usr/local/bin" "$MGup/go127/bin"
sed 's/@MAVERGREEN_VERSION@/9.9/' "$here/../scripts/mavergreen.sh" > "$Vup/usr/local/bin/mavergreen"; chmod +x "$Vup/usr/local/bin/mavergreen"
cp -R "$stg/usr/local/mavergreen/go126" "$MGup/"
echo go > "$MGup/go127/bin/go"
xplist "$MGup/go127/mavergreen.plist" product go127 group go line 127 identifier dev.mavergreen.go127 version 1
sh "$Vup/usr/local/bin/mavergreen" --root "$Vup" link go126; sh "$Vup/usr/local/bin/mavergreen" --root "$Vup" link go127
[ "$(cat "$MGup/var/mavergreen/selections/go")" = go126 ] || fail "fixture: the first member linked is selected"
sh "$w/scr-go/preinstall" /x.pkg "$Vup/" "$Vup/" || fail "the selected member's upgrade preinstall must succeed"
[ ! -e "$MGup/go126" ] || fail "the upgrade preinstall clears the selected member's tree"
[ "$(cat "$MGup/var/mavergreen/selections/go")" = go126 ] || fail "an upgrade's preinstall never changes the group's selection"
cp -R "$stg/usr/local/mavergreen/go126" "$MGup/"
sh "$w/scr-go/postinstall" /x.pkg "$Vup/" "$Vup/" || fail "the selected member's upgrade postinstall must succeed"
[ "$(cat "$MGup/var/mavergreen/selections/go")" = go126 ] || fail "upgrading the selected line keeps it selected"
[ "$(readlink "$MGup/bin/go")" = ../go126/bin/go ] || fail "upgrading the selected line keeps its bare names: bin/go is $(readlink "$MGup/bin/go")"
[ "$(readlink "$MGup/bin/go-126")" = ../go126/bin/go ] || fail "upgrading a line puts its versioned names back"
[ "$(readlink "$MGup/bin/go-127")" = ../go127/bin/go ] || fail "upgrading one line leaves another line's links alone"


printf 'if [ -f "$ROOT/usr/local/mavergreen/openssh/bin/ssh" ]; then echo saw-old-tree >> "$ROOT/prehook.log"; else echo tree-gone >> "$ROOT/prehook.log"; fi\n' > "$w/prehook"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-pre" --preinstall-hook "$w/prehook" \
  || fail "staging with a preinstall hook must succeed"
Vp="$w/volpre"; MGp="$Vp/usr/local/mavergreen"
mkdir -p "$MGp/openssh/bin" "$MGp/openssh-other" "$MGp/bin"
echo old > "$MGp/openssh/bin/ssh"; echo keep > "$MGp/openssh-other/f"; ln -s ../openssh-other/f "$MGp/bin/f"
sh "$w/scr-pre/preinstall" /x.pkg "$Vp" "$Vp" || fail "preinstall must accept a target volume with no trailing slash"
[ ! -e "$MGp/openssh" ] || fail "preinstall clears the product tree when the volume has no trailing slash"
[ "$(cat "$Vp/prehook.log")" = saw-old-tree ] || fail "the preinstall hook runs before the tree is removed, so it can use the outgoing version"
[ -f "$MGp/openssh-other/f" ] || fail "preinstall removes only its own tree, never a sibling whose name it prefixes"
[ -L "$MGp/bin/f" ] || fail "preinstall never touches the link farm beyond its own product's links"

stubrm="$w/stubrm"; mkdir -p "$stubrm"; rmlog="$w/rmcalls.log"; : > "$rmlog"
printf '#!/bin/sh\necho rm "$@" >> "%s"\n' "$rmlog" > "$stubrm/rm"; chmod +x "$stubrm/rm"
mkdir -p "$MGp/openssh/bin"; echo old > "$MGp/openssh/bin/ssh"
PATH="$stubrm:$PATH" sh "$w/scr-pre/preinstall" /x.pkg >/dev/null 2>&1 || fail "preinstall with no target volume exits 0"
[ ! -s "$rmlog" ] || fail "preinstall with no target volume removes nothing anywhere: $(cat "$rmlog")"
[ -f "$MGp/openssh/bin/ssh" ] || fail "preinstall with no target volume leaves every tree alone"

if [ "$(id -u)" -eq 0 ]; then
  echo "note: running as root, which ignores directory permissions -- skipping the unremovable-tree case"
else
  chmod 555 "$MGp"
  rc=0; sh "$w/scr/preinstall" /x.pkg "$Vp/" "$Vp/" > "$w/pre-ro.out" 2>&1 || rc=$?
  chmod 755 "$MGp"
  [ "$rc" -eq 0 ] || fail "a tree preinstall cannot remove must never fail the install, got exit $rc"
  grep -q 'openssh: could not clear' "$w/pre-ro.out" || fail "a tree preinstall cannot remove is reported: [$(cat "$w/pre-ro.out")]"
  [ -d "$MGp/openssh" ] || fail "fixture: the unwritable parent must have kept the tree"
fi

V2="$w/vol-hooks"; T2="$V2/usr/local/mavergreen"; mkdir -p "$V2/usr/local/bin" "$T2"
sed 's/@MAVERGREEN_VERSION@/9.9/' "$here/../scripts/mavergreen.sh" > "$V2/usr/local/bin/mavergreen"
chmod +x "$V2/usr/local/bin/mavergreen"
printf 'false\n' > "$w/hook-false"
printf 'exit 0\n' > "$w/hook-exit"
printf 'if [ -z "$ROOT" ]; then false; fi\n' > "$w/hook-guarded"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-false" \
  --preinstall-hook "$w/hook-false" --postinstall-hook "$w/hook-false" || fail "staging with failing hooks must succeed"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-exit" \
  --preinstall-hook "$w/hook-exit" || fail "staging with an exiting hook must succeed"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-guarded" \
  --postinstall-hook "$w/hook-guarded" || fail "staging with a guarded hook must succeed"
cp -R "$st/usr/local/mavergreen/openssh" "$T2/"
"$V2/usr/local/bin/mavergreen" --root "$V2/" link openssh || fail "setup: link the installed version"
rc=0; sh "$w/scr-false/preinstall" /x.pkg "$V2/" "$V2/" 2>"$w/err" || rc=$?
[ "$rc" -ne 0 ] || fail "a failing preinstall hook must fail the install -- it is how a preset refuses a missing dependency"
[ -f "$T2/openssh/mavergreen.plist" ] || fail "a failing preinstall hook must stop the install before the tree is removed"
[ -L "$T2/bin/ssh" ] || fail "a failing preinstall hook must leave the installed version linked, as it was"
grep -q 'preinstall hook failed' "$w/err" || fail "the failure names the preinstall hook: $(cat "$w/err")"
sh "$w/scr-exit/preinstall" /x.pkg "$V2/" "$V2/" || fail "a hook that exits 0 early is not a failure"
[ ! -e "$T2/openssh" ] || fail "a hook's exit must not skip the tree removal -- each hook runs in a subshell"
cp -R "$st/usr/local/mavergreen/openssh" "$T2/"
rc=0; sh "$w/scr-false/postinstall" /x.pkg "$V2/" "$V2/" 2>"$w/err" || rc=$?
[ "$rc" -ne 0 ] || fail "a failing postinstall hook must fail the install, not be masked by the trailing exit 0"
grep -q 'postinstall hook failed' "$w/err" || fail "the failure names the postinstall hook: $(cat "$w/err")"
sh "$w/scr-guarded/postinstall" /x.pkg "$V2/" "$V2/" \
  || fail "a running-system step guarded by if [ -z \$ROOT ] is skipped on another volume, and the hook still succeeds"

printf 'echo inside)\n' > "$w/hook-paren"
printf 'echo "unbalanced\n' > "$w/hook-quote"
for h in hook-paren hook-quote; do
  rc=0; sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-$h" \
    --preinstall-hook "$w/$h" 2>"$w/err" || rc=$?
  [ "$rc" -eq 1 ] || fail "a preinstall hook that is not valid sh must be refused at staging ($h), got exit $rc"
  grep -q "$w/$h" "$w/err" || fail "the refusal names the hook ($h): $(cat "$w/err")"
  rc=0; sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-$h-post" \
    --postinstall-hook "$w/$h" 2>"$w/err" || rc=$?
  [ "$rc" -eq 1 ] || fail "a postinstall hook that is not valid sh must be refused at staging ($h), got exit $rc"
  grep -q "$w/$h" "$w/err" || fail "the refusal names the hook ($h): $(cat "$w/err")"
done

if [ "$(id -u)" -eq 0 ]; then
  echo "note: running as root, which ignores directory permissions -- skipping the failed-relink case"
else
  V3="$w/vol-relink"; T3="$V3/usr/local/mavergreen"; mkdir -p "$V3/usr/local/bin" "$T3"
  cp "$V2/usr/local/bin/mavergreen" "$V3/usr/local/bin/mavergreen"
  printf 'chmod 555 "$ROOT/usr/local/mavergreen/bin"; false\n' > "$w/hook-lockfarm"
  sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-lockfarm" \
    --preinstall-hook "$w/hook-lockfarm" || fail "staging with a farm-locking hook must succeed"
  cp -R "$st/usr/local/mavergreen/openssh" "$T3/"
  "$V3/usr/local/bin/mavergreen" --root "$V3/" link openssh || fail "setup: link the installed version"
  rc=0; sh "$w/scr-lockfarm/preinstall" /x.pkg "$V3/" "$V3/" 2>"$w/err" || rc=$?
  chmod 755 "$T3/bin"
  [ "$rc" -ne 0 ] || fail "a failing preinstall hook fails the install even when the relink fails"
  [ ! -L "$T3/bin/ssh" ] || fail "fixture: the locked farm must have kept the relink out"
  grep -q 'could not relink; run `mavergreen link openssh`' "$w/err" || fail "a failed relink is reported with its remedy: $(cat "$w/err")"
  ! grep -q 'left in place' "$w/err" || fail "a failed relink must not claim the installed version is left in place: $(cat "$w/err")"
fi

printf 'if [ -f "$ROOT/Library/Application Support/Mavergreen/openssh-updater.app/Contents/Stale" ]; then echo saw-old-bundle >> "$ROOT/bundlehook.log"; else echo bundle-gone >> "$ROOT/bundlehook.log"; fi\n' > "$w/bundlehook"
sh "$S" --stage "$st" --product openssh --name OpenSSH --version 1 --scripts-out "$w/scr-bundle" \
  --updater-app "$APP" --preinstall-hook "$w/bundlehook" || fail "staging with an updater and a preinstall hook must succeed"
mkvol() {
  _v="$1"; rm -rf "$_v" "$_v.out"; mkdir -p "$_v.out/escape.app" "$_v.out/linked/x.app"
  _u="$_v/Library/Application Support/Mavergreen"
  mkdir -p "$_u/openssh-updater.app/Contents" "$_u/other-updater.app" "$_v/Library/LaunchAgents" "$_v/Library/NotABundle" \
    "$_v/usr/local/mavergreen/openssh" "$_v/usr/local/mavergreen/other/x.app" "$_v/Library/Java/JavaVirtualMachines/x.jdk/Contents"
  : > "$_v/Library/Java/JavaVirtualMachines/x.jdk/Contents/Stale"
  : > "$_u/openssh-updater.app/Contents/Stale"; : > "$_u/openssh-updater.app/Contents/Info.plist"
  : > "$_v/Library/LaunchAgents/dev.mavergreen.openssh-updatecheck.plist"; : > "$_v/Library/NotABundle/f"
  ln -s "$_v.out/linked" "$_v/Library/Linked"; ln -s "$_v.out/escape.app" "$_v/Library/Symlinked.app"
}
V4="$w/vol-bundles"; mkvol "$V4"; M4="$V4/usr/local/mavergreen/openssh/mavergreen.plist"
{ printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>outside</key><array>\n'
for o in "Library/Application Support/Mavergreen/openssh-updater.app" "Library/LaunchAgents/dev.mavergreen.openssh-updatecheck.plist" \
  Library/NotABundle ../vol-bundles.out/escape.app "$V4.out/escape.app" Library/Linked/x.app Library/Symlinked.app \
  usr/local/mavergreen/other/x.app "Library/./Application Support/Mavergreen/other-updater.app" "Library/Missing.app" \
  Library/Java/JavaVirtualMachines/x.jdk; do
  printf '<string>%s</string>\n' "$o"
done
printf '</array></dict></plist>\n'; } > "$M4"
sh "$w/scr-bundle/preinstall" /x.pkg "$V4/" "$V4/" 2>"$w/err" || fail "a preinstall that clears the installed bundles must succeed: $(cat "$w/err")"
[ "$(cat "$V4/bundlehook.log")" = saw-old-bundle ] \
  || fail "the product's preinstall hook runs before its bundles are cleared, so it can unload a kext first"
[ ! -e "$V4/Library/Application Support/Mavergreen/openssh-updater.app" ] \
  || fail "the installed manifest's updater bundle is cleared, so a file the new version drops cannot break its seal"
[ ! -e "$V4/Library/Java/JavaVirtualMachines/x.jdk" ] || fail "an installed .jdk bundle is cleared like an .app, so a file the new version drops cannot linger"
[ -f "$V4/Library/LaunchAgents/dev.mavergreen.openssh-updatecheck.plist" ] || fail "a listed file is left for the payload to overwrite"
[ -f "$V4/Library/NotABundle/f" ] || fail "a listed directory that is not a bundle is never cleared"
[ -d "$V4.out/escape.app" ] || fail "an entry that climbs out of the volume is never cleared"
[ -d "$V4.out/linked/x.app" ] || fail "an entry whose parent resolves outside the volume is never cleared"
[ -L "$V4/Library/Symlinked.app" ] || fail "a bundle entry that is a symlink is not a bundle directory, and is left alone"
[ -d "$V4/usr/local/mavergreen/other/x.app" ] || fail "an entry inside the mavergreen tree is never cleared"
[ -d "$V4/Library/Application Support/Mavergreen/other-updater.app" ] || fail "an entry with a ./ component is never cleared"
for nm in missing invalid; do
  V5="$w/vol-$nm"; mkvol "$V5"
  [ "$nm" = missing ] || printf 'not a plist\n' > "$V5/usr/local/mavergreen/openssh/mavergreen.plist"
  sh "$w/scr-bundle/preinstall" /x.pkg "$V5/" "$V5/" 2>"$w/err" || fail "a preinstall with a $nm installed manifest must succeed: $(cat "$w/err")"
  [ -f "$V5/Library/Application Support/Mavergreen/openssh-updater.app/Contents/Stale" ] \
    || fail "with a $nm installed manifest, no bundle is cleared"
done

stp="$w/stage-porthole"; mkdir -p "$stp/usr/local/mavergreen/porthole/bin"
echo porthole > "$stp/usr/local/mavergreen/porthole/bin/porthole"
SCRP="$w/scr-porthole"
sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$SCRP" \
  --requires container-tools \
  || fail "staging porthole with --requires container-tools must succeed"
sh -n "$SCRP/preinstall" || fail "generated preinstall with --requires must be valid sh"

Vreq="$w/vol-requires-ok"; mkdir -p "$Vreq/usr/local/mavergreen/container-tools"
: > "$Vreq/usr/local/mavergreen/container-tools/mavergreen.plist"
sh "$SCRP/preinstall" /x.pkg "$Vreq/" "$Vreq/" || fail "preinstall proceeds when the required product's manifest exists"

Vmiss="$w/vol-requires-missing"; mkdir -p "$Vmiss/usr/local/mavergreen/porthole/bin" "$Vmiss/usr/local/bin"
echo old > "$Vmiss/usr/local/mavergreen/porthole/bin/porthole"
mglog="$w/mg-req.log"; : > "$mglog"
printf '#!/bin/sh\necho called "$@" >> "%s"\n' "$mglog" > "$Vmiss/usr/local/bin/mavergreen"
chmod +x "$Vmiss/usr/local/bin/mavergreen"
rc=0; sh "$SCRP/preinstall" /x.pkg "$Vmiss/" "$Vmiss/" 2>"$w/req-err" || rc=$?
[ "$rc" -eq 1 ] || fail "preinstall must exit 1 when a required product is missing, got $rc"
grep -q "Porthole needs container-tools installed first" "$w/req-err" \
  || fail "the refusal names this product's display name and the missing requirement: $(cat "$w/req-err")"
grep -q "https://github.com/Mavergreen/container-tools/releases/latest" "$w/req-err" \
  || fail "the refusal names the missing requirement's releases URL: $(cat "$w/req-err")"
[ -f "$Vmiss/usr/local/mavergreen/porthole/bin/porthole" ] \
  || fail "a missing requirement must leave the existing installed tree untouched"
[ ! -s "$mglog" ] || fail "a missing requirement is checked before mavergreen unlink runs: $(cat "$mglog")"

SCRP2="$w/scr-porthole2"
sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$SCRP2" \
  --requires container-tools --requires openssh \
  || fail "staging porthole with two --requires must succeed"
Vtwo="$w/vol-requires-two"; mkdir -p "$Vtwo/usr/local/mavergreen/openssh"
: > "$Vtwo/usr/local/mavergreen/openssh/mavergreen.plist"
rc=0; sh "$SCRP2/preinstall" /x.pkg "$Vtwo/" "$Vtwo/" 2>"$w/req-err2" || rc=$?
[ "$rc" -eq 1 ] || fail "preinstall must exit 1 when one of two requirements is missing, got $rc"
grep -q "container-tools" "$w/req-err2" || fail "the missing requirement (container-tools) must be named: $(cat "$w/req-err2")"
grep -q "openssh" "$w/req-err2" && fail "the satisfied requirement (openssh) must not be named: $(cat "$w/req-err2")"

rc=0; sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$w/scr-badreq" \
  --requires nonexistent-product 2>"$w/err" || rc=$?
[ "$rc" -eq 2 ] || fail "staging with an unregistered --requires must exit 2, got $rc"
grep -q nonexistent-product "$w/err" || fail "the refusal names the unregistered requirement: $(cat "$w/err")"

rc=0; sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$w/scr-selfreq" \
  --requires porthole 2>"$w/err" || rc=$?
[ "$rc" -eq 2 ] || fail "staging with --requires naming the product itself must exit 2, got $rc"
grep -q porthole "$w/err" || fail "the refusal names the self-requirement: $(cat "$w/err")"

reqvol() {
  _rv="$1"; shift
  mkdir -p "$_rv/usr/local/mavergreen/porthole/bin" "$_rv/usr/local/bin"
  echo old > "$_rv/usr/local/mavergreen/porthole/bin/porthole"
  printf '#!/bin/sh\necho called "$@" >> "%s"\n' "$mglog" > "$_rv/usr/local/bin/mavergreen"
  chmod +x "$_rv/usr/local/bin/mavergreen"
  while [ $# -ge 2 ]; do
    mkdir -p "$_rv/usr/local/mavergreen/$1"
    _rvp="$_rv/usr/local/mavergreen/$1/mavergreen.plist"
    if [ "$2" = - ]; then
      xplist "$_rvp" name x
    else
      xplist "$_rvp" version "$2"
    fi
    shift 2
  done
}
SCRM="$w/scr-porthole-min"
sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$SCRM" \
  --requires 'container-tools>=20261019.1' \
  || fail "staging porthole with --requires container-tools>=20261019.1 must succeed"
sh -n "$SCRM/preinstall" || fail "generated preinstall with a minimum must be valid sh"
PR="$w/portability"; mkdir -p "$PR/.github/workflows"; cp "$SCRM/preinstall" "$PR/preinstall.sh"
printf 'name: release\non: push\njobs:\n  b:\n    runs-on: ubuntu-latest\n    steps:\n      - run: "true"\n' > "$PR/.github/workflows/release.yml"
(cd "$PR" && git init -q && git add -A) || fail "could not make a repo of the generated preinstall"
FLEET="$(sh "$here/../scripts/fetch_fleet.sh" "$here/../components/fleet")" || fail "could not get the pinned mavergreen-fleet"
"$FLEET" check --rule shell-portability "$PR" >"$w/err" 2>&1 \
  || fail "generated preinstall with a minimum must pass fleet's shell-portability: $(cat "$w/err")"
grep -q mavergreen_vercmp "$SCRP/preinstall" && fail "a preinstall with no minimum carries no comparator"
for v in 20261019.1 20261019.2; do
  V="$w/vol-min-$v"; reqvol "$V" container-tools "$v"
  sh "$SCRM/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" \
    || fail "preinstall proceeds when the required product is at $v (minimum 20261019.1): $(cat "$w/err")"
  [ ! -s "$w/err" ] || fail "a met minimum ($v) prints nothing: $(cat "$w/err")"
done
V="$w/vol min old"; : > "$mglog"; reqvol "$V" container-tools 20261018.9
rc=0; sh "$SCRM/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" || rc=$?
[ "$rc" -eq 1 ] || fail "preinstall must exit 1 when the required product is older than the minimum, got $rc"
[ "$(cat "$w/err")" = "Porthole needs container-tools 20261019.1 or newer (installed: 20261018.9): https://github.com/Mavergreen/container-tools/releases/latest -- update it, then run this installer again." ] \
  || fail "the refusal names the requirement, its minimum and the installed version: $(cat "$w/err")"
[ -f "$V/usr/local/mavergreen/porthole/bin/porthole" ] \
  || fail "an unmet minimum must leave the existing installed tree untouched"
[ ! -s "$mglog" ] || fail "an unmet minimum is checked before mavergreen unlink runs: $(cat "$mglog")"
V="$w/vol min ok"; reqvol "$V" container-tools 20261019.1
sh "$SCRM/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" \
  || fail "a volume path containing a space must work with a minimum: $(cat "$w/err")"
for v in - 1.0-rc1 dict; do
  V="$w/vol-min-unorderable$v"
  case "$v" in
    -) reqvol "$V" container-tools -; shown=none ;;
    dict) reqvol "$V" container-tools -; shown='Dict {'
      printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>version</key><dict><key>a</key><string>1</string></dict></dict></plist>\n' > "$V/usr/local/mavergreen/container-tools/mavergreen.plist" ;;
    *) reqvol "$V" container-tools "$v"; shown="$v" ;;
  esac
  rc=0; sh "$SCRM/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" || rc=$?
  [ "$rc" -eq 1 ] || fail "preinstall must exit 1 when the installed version ($v) cannot be compared, got $rc"
  [ "$(cat "$w/err")" = "Porthole needs container-tools 20261019.1 or newer, but its installed version ($shown) cannot be compared: https://github.com/Mavergreen/container-tools/releases/latest -- update it, then run this installer again." ] \
    || fail "the refusal says the installed version ($v) cannot be compared: $(cat "$w/err")"
  [ -f "$V/usr/local/mavergreen/porthole/bin/porthole" ] \
    || fail "an uncomparable installed version ($v) must leave the existing installed tree untouched"
done

SCRR="$w/scr-porthole-rec"
sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$SCRR" \
  --requires 'longboat>=20261019.1' --requires sdk10-9 \
  || fail "staging porthole with a minimum and a bare requirement must succeed"
MP="$stp/usr/local/mavergreen/porthole/mavergreen.plist"
[ "$("$SD" plist get "$MP" requires:0)" = 'longboat>=20261019.1' ] && [ "$("$SD" plist get "$MP" requires:1)" = sdk10-9 ] \
  || fail "stage_product records each --requires in the manifest, in order, as given"
"$SD" plist get "$MP" requires:2 >/dev/null 2>&1 && fail "the manifest's requires has only the entries given"
grep -q 'longboat' "$SCRR/preinstall" && grep -q 'sdk10-9' "$SCRR/preinstall" \
  || fail "recording requires in the manifest leaves the preinstall checking them"
SCRM2="$w/scr-porthole-min2"
sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$SCRM2" \
  --requires 'container-tools>=20261019.1' --requires 'openssh>=9.9p2' \
  || fail "staging porthole with two minimums must succeed"
[ "$(grep -c '^mavergreen_vercmp()' "$SCRM2/preinstall")" -eq 1 ] \
  || fail "the comparator is inlined once, however many minimums there are"
V="$w/vol-min-one-unmet"; reqvol "$V" container-tools 20261019.1 openssh 9.9p1
rc=0; sh "$SCRM2/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" || rc=$?
[ "$rc" -eq 1 ] || fail "preinstall must exit 1 when one of two minimums is unmet, got $rc"
[ "$(cat "$w/err")" = "Porthole needs openssh 9.9p2 or newer (installed: 9.9p1): https://github.com/Mavergreen/openssh/releases/latest -- update it, then run this installer again." ] \
  || fail "only the unmet minimum (openssh) is named: $(cat "$w/err")"
V="$w/vol-min-both-unmet"; reqvol "$V" container-tools 20261018.9 openssh 9.9p1
rc=0; sh "$SCRM2/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" || rc=$?
[ "$rc" -eq 1 ] || fail "preinstall must exit 1 when both minimums are unmet, got $rc"
[ "$(cat "$w/err")" = "Porthole needs container-tools 20261019.1 or newer (installed: 20261018.9): https://github.com/Mavergreen/container-tools/releases/latest -- update it, then run this installer again.
Porthole needs openssh 9.9p2 or newer (installed: 9.9p1): https://github.com/Mavergreen/openssh/releases/latest -- update it, then run this installer again." ] \
  || fail "both unmet minimums must be named: $(cat "$w/err")"

V="$w/vol-nomin-any"; reqvol "$V" container-tools 1.0-rc1
sh "$SCRP/preinstall" /x.pkg "$V/" "$V/" 2>"$w/err" \
  || fail "--requires with no minimum passes with any installed version: $(cat "$w/err")"

SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || fail "fetch_stevedore.sh failed"
for u in 077 022; do
  mkdir -p "$w/um$u/usr/local/mavergreen/openssh/bin"; echo ssh > "$w/um$u/usr/local/mavergreen/openssh/bin/ssh"
  (umask $u; sh "$S" --stage "$w/um$u" --product openssh --name OpenSSH --version 1 --scripts-out "$w/umscr$u") >/dev/null 2>&1 || fail "stage_product must run under umask $u"
  SOURCE_DATE_EPOCH=1700000000 "$SD" component --root "$w/um$u" --scripts "$w/umscr$u" --identifier dev.mavergreen.openssh --version 1 --install-location / --mtime 1700000000 --out "$w/um$u.pkg" || fail "component must build under umask $u"
done
cmp "$w/um077.pkg" "$w/um022.pkg" || fail "stage_product output ignores umask"

for bad in 'container-tools>=' 'container-tools>=1.0-rc1' 'container-tools>=abc' '>=20261019.1'; do
  rc=0; sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$w/scr-badmin" \
    --requires "$bad" 2>"$w/err" || rc=$?
  [ "$rc" -eq 2 ] || fail "staging with --requires $bad must exit 2, got $rc"
  case "$bad" in
    '>='*) want="stage_product: --requires $bad names no product" ;;
    *) want="stage_product: --requires $bad: '${bad#*>=}' is not an orderable version (see scripts/lib/vercmp.sh)" ;;
  esac
  [ "$(cat "$w/err")" = "$want" ] || fail "the refusal names the value $bad: $(cat "$w/err")"
done

mkdir -p "$stp/usr/local/mavergreen/porthole/share/man/man3"
echo p > "$stp/usr/local/mavergreen/porthole/share/man/man3/p.3"
sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$w/scr-exdir" \
  --exclude share/man/man3/ --exclude 'share/nothing/' --exclude bin/porthole 2>"$w/err" \
  || fail "staging with a directory --exclude, one matching nothing staged as a plain one may, must succeed: $(cat "$w/err")"
[ "$("$SD" plist get "$MP" exports-exclude:0)" = share/man/man3/ ] && [ "$("$SD" plist get "$MP" exports-exclude:1)" = share/nothing/ ] \
  && [ "$("$SD" plist get "$MP" exports-exclude:2)" = bin/porthole ] \
  || fail "--exclude entries reach the manifest as given, a directory's trailing / included"
for bad in / /usr/local/ /abs ../x/ 'share/../x/' ./x 'share//man/' ''; do
  rc=0; sh "$S" --stage "$stp" --product porthole --name Porthole --version 1 --scripts-out "$w/scr-exbad" \
    --exclude "$bad" 2>"$w/err" || rc=$?
  [ "$rc" -eq 2 ] || fail "staging with --exclude '$bad' must exit 2, got $rc"
  grep -qF -- "--exclude" "$w/err" || fail "the refusal of --exclude '$bad' names the option: $(cat "$w/err")"
done

echo "PASS: stage-product"
