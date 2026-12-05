#!/bin/sh
# platform: host-agnostic -- the lookup implementation only runs on native Intel Mavericks.
# spec: tests/policy-updater-registration-test.sh -- observe a registered installed updater through LaunchServices without launching it.
set -eu
LC_ALL=C;PATH=/usr/bin:/bin:/usr/sbin:/sbin;export LC_ALL PATH
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
if [ "${1:-}" = --verify ]; then
  shift
  exec sh "$here/verify-updater-registration.sh" "$@"
fi
blocked() { printf 'inspect-updater-registration: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
[ "$#" = 2 ] || blocked 'usage: inspect-updater-registration.sh PRODUCT NEW_REPORT'
short=$1;out=$2
os=$(uname -s) && kernel=$(uname -r) && process=$(uname -m) || blocked 'cannot identify the execution host'
[ "$os" = Darwin ] || blocked 'requires native Mavericks'
# platform: guarded macOS-only call -- measure the actual OS version before launching the read-only probe.
version=$(/usr/bin/sw_vers -productVersion) || blocked 'cannot identify the system version'
hardware=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$scripts/lib/host-arch.sh"; mavergreen_host_arch) ||
  blocked 'cannot identify the hardware architecture'
sh "$here/mavericks-runtime-host.sh" "$os" "$version" "$kernel" "$process" "$hardware" || blocked 'requires native Mavericks'
identifier=$(sh "$scripts/product-name.sh" identifier "$short" 2>/dev/null) || blocked 'unknown registered product'
bundle=$(sh "$scripts/product-name.sh" updater-bundle-id "$short") || blocked 'cannot read the registered bundle identity'
relative=$(sh "$scripts/product-name.sh" updater-app "$short") || blocked 'cannot read the registered updater path'
label=$(sh "$scripts/product-name.sh" agent-label "$short") || blocked 'cannot read the registered agent identity'
app=/$relative
agent=Library/LaunchAgents/$label.plist
prefix=/usr/local/mavergreen/$short
manifest=$prefix/mavergreen.plist
info=$app/Contents/Info.plist
exe=$app/Contents/MacOS/$(basename "$app" .app)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
case "$parent/" in "$app/"*|"$prefix/"*|/Library/LaunchAgents/*)blocked 'select a report path outside the installed files';;esac
out=$parent/$(basename "$out")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
w=$(mktemp -d "$parent/.updater-registration.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
. "$scripts/lib/standalone-tree.sh"
shipyard_standalone_real_parents / "${manifest#/}" && [ -f "$manifest" ] && [ ! -L "$manifest" ] ||
  blocked 'cannot read the physical installed product manifest'
reader=$(sh "$scripts/fetch_stevedore.sh") || blocked 'cannot locate the pinned plist reader'
STEVEDORE="$reader" sh "$here/updater-agent-mode.sh" / "$agent" "$relative" ||
  blocked 'the physical installed updater or its scheduled background mode could not be verified'
installed_id=$("$reader" plist get "$manifest" identifier) && installed_product=$("$reader" plist get "$manifest" product) &&
  installed_version=$("$reader" plist get "$manifest" version) || blocked 'cannot read the installed product identity'
installed_bundle=$("$reader" plist get "$info" CFBundleIdentifier) && installed_label=$("$reader" plist get "/$agent" Label) ||
  blocked 'cannot read the installed updater identities'
[ "$installed_product:$installed_id:$installed_bundle:$installed_label" = "$short:$identifier:$bundle:$label" ] ||
  blocked 'installed identities differ from the registered product and updater'
case "$installed_version" in ''|*[!A-Za-z0-9._+-]*)blocked 'invalid installed product version';;esac
fingerprints() {
  for name in manifest info executable agent;do
    case "$name" in manifest)path=$manifest;;info)path=$info;;executable)path=$exe;;agent)path=/$agent;;esac
    sha=$(digest "$path") || return 2
    owner=$(/usr/bin/stat -f '%u:%g' "$path") || return 2
    printf 'identity\t%s-sha256\t%s\nidentity\t%s-owner\t%s\n' "$name" "$sha" "$name" "$owner"
  done
}
fingerprints > "$w/installed" || blocked 'cannot fingerprint the installed updater and agent'

clang=$(sh "$scripts/fetch_clang22.sh" "$scripts/../components/clang22") || blocked 'cannot locate the pinned clang22'
sdk=$(unset MAVERICKS_SDK_URL MAVERICKS_SDK_SHA256 MAVERICKS_SDK_SETTINGS_JSON; sh "$scripts/fetch_sdk.sh" --arch x86_64) ||
  blocked 'cannot locate the pinned Mavericks SDK'
mkdir "$w/tmp"
env -i PATH="$PATH" LC_ALL=C TMPDIR="$w/tmp" "$clang/bin/clang" --no-default-config --target=x86_64-apple-macos10.9 \
  -isysroot "$sdk" -fuse-ld=lld --ld-path="$clang/bin/ld64.lld" -framework CoreServices -framework CoreFoundation \
  "$here/fixtures/updater-registration.c" -o "$w/lookup" || blocked 'cannot compile the Mavericks lookup probe'
status=0
"$w/lookup" "$bundle" "$app" > "$w/lookup.tsv" || status=$?
[ "$status" -le 1 ] || blocked 'could not read the LaunchServices result'
fingerprints > "$w/after" && cmp -s "$w/installed" "$w/after" || blocked 'installed files changed during the lookup'

verdict=pass;next=-
if [ "$status" = 1 ];then verdict=fail;next='inspect the current LaunchServices lookup';fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tlookup-mode\tbundle-id-read-only\n'
  printf 'identity\tproduct\t%s\nidentity\tproduct-version\t%s\nidentity\tproduct-identifier\t%s\n' "$short" "$installed_version" "$identifier"
  printf 'identity\tupdater-bundle-id\t%s\nidentity\tupdater-bundle-path\t%s\nidentity\tagent-label\t%s\n' "$bundle" "$app" "$label"
  printf 'identity\truntime-os-version\t%s\nidentity\truntime-kernel\t%s\nidentity\tagent-mode\tbackground\n' "$version" "$kernel"
  cat "$w/installed" "$w/lookup.tsv"
  printf 'result\tupdater-launchservices\t%s\t%s\tread-only installed bundle registration lookup\t%s\n' "$verdict" "$short" "$next"
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the lookup report'
pending=$(mktemp "$out.pending.XXXXXX") || blocked 'cannot stage the new report'
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the lookup report'
exit "$status"
