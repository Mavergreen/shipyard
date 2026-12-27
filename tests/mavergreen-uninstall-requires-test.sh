#!/bin/sh
# platform: host-agnostic
#   usage: mavergreen-uninstall-requires-test.sh
#          `mavergreen --root VOL uninstall` refuses to remove a product that another installed product's
#          manifest requires (`requires`, or `requires-on-host` for any arch, since VOL is not /), naming
#          both, and removes nothing; a SHORT>=FLOOR entry counts as its SHORT, and only an exact name
#          counts. Once the dependent is gone the product uninstalls. Manifests are written as XML and
#          read with stevedore, and with PlistBuddy where there is one. Exit 0 clean, 1 on failure.
# spec: shipyard .superpowers/QUEUE.md "425. `mavergreen uninstall` ignores a manifest's `requires`"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
S="$root/scripts"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/mavergreen-uninstall-requires.XXXXXX")"
trap 'rm -rf "$w"' EXIT
w="$(cd -P "$w" && pwd)"
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
STEVEDORE="$(sh "$S/fetch_stevedore.sh")"; export STEVEDORE

# platform: uninstall calls pkgutil where it is found; a stand-in keeps a Mac's receipts out of it.
stub="$w/stub"; mkdir -p "$stub"
printf '#!/bin/sh\nexit 0\n' > "$stub/pkgutil"; chmod +x "$stub/pkgutil"

mkproduct() {
  _v="$1"; _p="$2"; shift 2
  mkdir -p "$_v/usr/local/mavergreen/$_p/bin"
  echo "$_p" > "$_v/usr/local/mavergreen/$_p/bin/$_p"
  {
    printf '<?xml version="1.0" encoding="UTF-8"?>\n'
    printf '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
    printf '<plist version="1.0">\n<dict>\n'
    printf '  <key>product</key>\n  <string>%s</string>\n' "$_p"
    printf '  <key>group</key>\n  <string>%s</string>\n' "$_p"
    printf '  <key>identifier</key>\n  <string>dev.mavergreen.%s</string>\n' "$_p"
    printf '  <key>version</key>\n  <string>1.0</string>\n'
    for _k in requires requires-on-host; do
      _any=0
      for _e in "$@"; do
        case "$_e" in "$_k="*) ;; *) continue ;; esac
        [ "$_any" -eq 1 ] || { printf '  <key>%s</key>\n  <array>\n' "$_k"; _any=1; }
        printf '    <string>%s</string>\n' "${_e#*=}"
      done
      [ "$_any" -eq 0 ] || printf '  </array>\n'
    done
    printf '</dict>\n</plist>\n'
  } > "$_v/usr/local/mavergreen/$_p/mavergreen.plist"
}

nopb="$w/no-plistbuddy"
readers="stevedore"
[ ! -x /usr/libexec/PlistBuddy ] || readers="$readers plistbuddy"
for rd in $readers; do
  case "$rd" in
    stevedore) set -- MAVERGREEN_PLISTBUDDY="$nopb" STEVEDORE="$STEVEDORE" ;;
    plistbuddy) set -- STEVEDORE= ;;
  esac
  mg() { _vol="$1"; shift; env PATH="$stub:$PATH" "$@" sh "$S/mavergreen.sh" --root "$_vol" uninstall "$un"; }

  for spec in "requires=recaulk" "requires=recaulk>=20261121.1" "requires-on-host=x86_64:recaulk" \
              "requires-on-host=arm64:recaulk>=20261121.1"; do
    V="$w/$rd-$(printf '%s' "$spec" | tr -c 'a-z0-9' -)"
    mkproduct "$V" recaulk
    mkproduct "$V" macfuse "$spec"
    un=recaulk; rc=0; mg "$V" "$@" > "$w/out" 2>&1 || rc=$?
    [ "$rc" -eq 1 ] || fail "$rd, $spec: uninstalling a product another requires must exit 1, got $rc: $(cat "$w/out")"
    [ -f "$V/usr/local/mavergreen/recaulk/mavergreen.plist" ] && [ -f "$V/usr/local/mavergreen/recaulk/bin/recaulk" ] \
      || fail "$rd, $spec: a refused uninstall removes nothing"
    grep -qx 'mavergreen: macfuse requires recaulk' "$w/out" \
      || fail "$rd, $spec: the refusal names the dependent and what it requires: $(cat "$w/out")"
    grep -qx 'sudo mavergreen uninstall macfuse' "$w/out" \
      || fail "$rd, $spec: the refusal says to uninstall the dependent first: $(cat "$w/out")"
    un=macfuse; rc=0; mg "$V" "$@" > "$w/out" 2>&1 || rc=$?
    [ "$rc" -eq 0 ] || fail "$rd, $spec: the dependent itself uninstalls: $(cat "$w/out")"
    un=recaulk; rc=0; mg "$V" "$@" > "$w/out" 2>&1 || rc=$?
    [ "$rc" -eq 0 ] || fail "$rd, $spec: once its dependent is gone the product uninstalls: $(cat "$w/out")"
    [ ! -e "$V/usr/local/mavergreen/recaulk" ] || fail "$rd, $spec: the product is removed once nothing requires it"
  done

  V="$w/$rd-lookalike"
  mkproduct "$V" recaulk
  mkproduct "$V" recaulk-extra
  mkproduct "$V" other "requires=recaulk-extra" "requires=recaulkx>=1" "requires-on-host=x86_64:xrecaulk"
  un=recaulk; rc=0; mg "$V" "$@" > "$w/out" 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "$rd: requiring recaulk-extra, recaulkx or xrecaulk does not require recaulk: $(cat "$w/out")"

  V="$w/$rd-both"
  mkproduct "$V" sdk
  mkproduct "$V" clang "requires=sdk"
  mkproduct "$V" tool "requires=sdk>=2"
  ln -s ../../sdk/bin/sdk "$V/usr/local/mavergreen/clang/bin/sdk"
  un=sdk; rc=0; mg "$V" "$@" > "$w/out" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fail "$rd: linking in and requiring both refuse: $rc"
  [ "$(grep -c '^sudo mavergreen uninstall ' "$w/out")" -eq 2 ] \
    || fail "$rd: one sudo line per dependent, however it depends: $(cat "$w/out")"
  grep -qx 'sudo mavergreen uninstall clang' "$w/out" && grep -qx 'sudo mavergreen uninstall tool' "$w/out" \
    || fail "$rd: every dependent is named: $(cat "$w/out")"
  grep -qx 'mavergreen: tool requires sdk' "$w/out" || fail "$rd: a requirer is named with what it requires: $(cat "$w/out")"
  [ -f "$V/usr/local/mavergreen/sdk/mavergreen.plist" ] || fail "$rd: a refusal for two dependents removes nothing"
done

[ "$fails" -eq 0 ] || exit 1
echo "PASS: mavergreen-uninstall-requires"
