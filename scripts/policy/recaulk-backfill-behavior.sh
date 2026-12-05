#!/bin/sh
# platform: host-agnostic -- the selected package's runtime behavior is observed only on actual native Mavericks.
# spec: tests/recaulk-backfill-runtime-test.sh -- linked probes must bind selected package bytes and actual static and dylib behavior.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
LC_ALL=C; export LC_ALL
PATH=/usr/bin:/bin:/usr/sbin:/sbin; export PATH
blocked() { printf 'recaulk-backfill-behavior: %s\n' "$1" >&2; exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2; printf '%s\n' "${hash%% *}"; }
[ "$#" = 3 ] || blocked 'usage: recaulk-backfill-behavior.sh PACKAGE EXPECTED_SHA256 NEW_REPORT'
package=$1; expected=$2; out=$3
case "$expected" in ''|*[!a-f0-9]*) blocked 'invalid package SHA-256';; esac
[ "${#expected}" = 64 ] || blocked 'invalid package SHA-256'
os=$(uname -s) && kernel=$(uname -r) && process=$(uname -m) || blocked 'cannot identify the execution host'
case "$os" in Darwin);;*) blocked 'requires a native Mavericks host';; esac
# platform: guarded macOS-only call -- the behavioral probe needs the stock 10.9 runtime.
os_version=$(/usr/bin/sw_vers -productVersion) || blocked 'cannot identify the Darwin version'
hardware=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$scripts/lib/host-arch.sh"; mavergreen_host_arch) ||
  blocked 'cannot identify the native hardware architecture'
sh "$here/mavericks-runtime-host.sh" "$os" "$os_version" "$kernel" "$process" "$hardware" ||
  blocked 'requires a native Mavericks host'
[ -f "$package" ] && [ ! -L "$package" ] || blocked 'select a regular Recaulk package'
case "$package" in /*);;*) package=$PWD/$package;; esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
out=$parent/$(basename "$out")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
w=$(mktemp -d "$parent/.recaulk-backfill-behavior.XXXXXX")
pending=
trap 'rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"' EXIT
mkdir "$w/tmp" "$w/libraries"
cp "$package" "$w/package.pkg" || blocked 'cannot retain the selected package'
[ "$(digest "$w/package.pkg")" = "$expected" ] || blocked 'package SHA-256 differs from the selected value'
prefix=usr/local/mavergreen/recaulk
identifier=$(sh "$scripts/product-name.sh" identifier recaulk) || blocked 'cannot read the registered Recaulk identity'
sh "$scripts/pkg_read.sh" volume "$w/package.pkg" "$w/volume" --manifest-origins > "$w/origins" ||
  blocked 'cannot read the selected installed package volume'
awk -F '\t' -v path="$prefix/mavergreen.plist" -v id="$identifier" '
  NR==1 {if($0!="schema\tshipyard-pkg-manifest-origins/v1")bad=1}
  NR==2 {if(NF!=5 || $1!="origin" || $2!=path || $3!=id || $5!="file")bad=1}
  NR==3 {if($0!="end\t1")bad=1}
  END{exit bad || NR!=3}
' "$w/origins" || blocked 'the selected package must own one registered Recaulk manifest'
tree=$w/volume/$prefix
manifest=$tree/mavergreen.plist
reader=$(sh "$scripts/fetch_stevedore.sh") || blocked 'cannot locate the pinned manifest reader'
product=$("$reader" plist get "$manifest" product) && installed_id=$("$reader" plist get "$manifest" identifier) &&
  version=$("$reader" plist get "$manifest" version) || blocked 'cannot read the selected manifest identity'
[ "$product:$installed_id" = "recaulk:$identifier" ] || blocked 'the package manifest differs from the registered Recaulk identity'
case "$version" in ''|*[!A-Za-z0-9._+-]*) blocked 'invalid Recaulk version';; esac
[ -d "$tree/lib" ] && [ ! -L "$tree/lib" ] && [ -d "$tree/include/recaulk" ] && [ ! -L "$tree/include/recaulk" ] ||
  blocked 'the package needs physical Recaulk library and include directories'
for library in librecaulk.a libRecaulkSystem.dylib; do
  input=$tree/lib/$library
  [ -f "$input" ] && [ ! -L "$input" ] && cp -p "$input" "$w/libraries/$library" ||
    blocked "the package needs a regular $library"
done
CL=$(sh "$scripts/fetch_clang22.sh" "$scripts/../components/clang22") || blocked 'cannot locate the pinned clang22'
SDK=$(unset MAVERICKS_SDK_URL MAVERICKS_SDK_SHA256 MAVERICKS_SDK_SETTINGS_JSON; sh "$scripts/fetch_sdk.sh" --arch x86_64) ||
  blocked 'cannot locate the pinned Mavericks SDK'

{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tpackage-sha256\t%s\n' "$expected"
  printf 'identity\tproduct\trecaulk\nidentity\tproduct-version\t%s\nidentity\truntime-os-version\t%s\nidentity\truntime-kernel\t%s\n' "$version" "$os_version" "$kernel"
} > "$w/report"
status=0
cd "$w"
for linkage in static dylib; do
  case "$linkage" in static) input=$w/libraries/librecaulk.a;; dylib) input=$w/libraries/libRecaulkSystem.dylib;; esac
  library_sha=$(digest "$input") || blocked "cannot digest the selected $linkage library"
  printf 'identity\t%s-library-sha256\t%s\n' "$linkage" "$library_sha" >> "$w/report"
  reason=
  if ! env -i PATH="$PATH" LC_ALL=C TMPDIR="$w/tmp" "$CL/bin/clang" --no-default-config -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" \
    -target x86_64-apple-macos10.9 -isysroot "$SDK" -isystem "$tree/include/recaulk" -std=c11 -Wall -Werror \
    "$here/fixtures/recaulk-api-contract.c" "$input" -o "$w/$linkage" > "$w/build.log" 2>&1; then
    cat "$w/build.log" >&2
    reason='the probe did not link to the selected library'
  elif ! env -i PATH="$PATH" LC_ALL=C TMPDIR="$w/tmp" DYLD_PRINT_LIBRARIES=1 DYLD_LIBRARY_PATH="$w/libraries" \
    "$w/$linkage" </dev/null > "$w/loads" 2>&1; then
    cat "$w/loads" >&2
    reason='the backfill behavior probe failed'
  else
    case "$linkage" in
      static) if grep -Fq libRecaulkSystem.dylib "$w/loads"; then reason='static probe loaded the shared Recaulk library'; fi;;
      dylib) if ! grep -Fxq "dyld: loaded: $input" "$w/loads"; then reason='shared probe did not load the exact selected library'; fi;;
    esac
  fi
  [ "$(digest "$input")" = "$library_sha" ] || blocked "the $linkage library changed during the probe"
  if [ -n "$reason" ]; then
    printf 'result\tbackfill-api-behavior\tfail\t%s\t%s\tfix the named native probe\n' "$linkage" "$reason" >> "$w/report"
    printf 'recaulk-backfill-behavior: %s: %s\n' "$linkage" "$reason" >&2
    status=1
  else
    printf 'result\tbackfill-api-behavior\tpass\t%s\tstrtonum, aligned_alloc, preadv and pwritev passed on native Mavericks\t-\n' "$linkage" >> "$w/report"
  fi
done
cmp -s "$package" "$w/package.pkg" || blocked 'the selected package changed while observing it'
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX") || exit 2
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the new report'
exit "$status"
