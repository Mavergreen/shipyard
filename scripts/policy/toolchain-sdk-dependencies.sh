#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-toolchain-sdk-dependencies-test.sh -- measure unconditional SDK dependencies and inspect their installed product manifests without changing them.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/requires.sh"
. "$SELF/lib/vercmp.sh"
. "$SELF/sdk-pins.sh"
report=no
if [ "${1:-}" = --report ];then report=yes;shift;fi
[ "$#" = 2 ] || exit 2
case "$1" in --manifest|--package|--installed-prefix) measurement=${1#--};; *)
 printf '%s\n' 'usage: toolchain-sdk-dependencies.sh [--report] --manifest FILE | --package PKG | --installed-prefix DIR' >&2;exit 2;;
esac
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-sdk-dependencies.XXXXXX")
trap 'rm -rf "$w"' EXIT
: > "$w/identities"
finish() {
 if [ "$report" = yes ];then
  case "$1" in
   0) verdict=pass;reason='both pinned SDK dependencies satisfy the selected measurement';fix=-;;
   1) verdict=fail;reason='selected toolchain SDK requirements or installed SDKs differ';fix='review the reported dependency findings';;
   2) verdict=blocked;reason='the toolchain SDK measurement did not complete';fix='supply readable registered manifests and SDK inputs';;
  esac
  {
   printf 'schema\tshipyard-policy/v1\nidentity\tscope\ttoolchain-sdk-dependencies\nidentity\texecution-authority\tnone\n'
   printf 'identity\tmeasurement\t%s\n' "$measurement"
   cat "$w/identities"
   printf 'result\ttoolchain-sdk-both\t%s\tclang22\t%s\t%s\n' "$verdict" "$reason" "$fix"
   printf 'end\t%s\n' "$(awk 'END{print NR+4}' "$w/identities")"
  } > "$w/report"
  sh "$SELF/policy/format.sh" validate "$w/report" || exit 2
  cat "$w/report" || exit 2
 fi
 exit "$1"
}
blocked() { printf 'toolchain-sdk-dependencies: %s\n' "$1" >&2;finish 2; }
status=0
reject() { printf 'toolchain-sdk-dependencies: %s\n' "$1" >&2;status=1; }
digest() { sum=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${sum%% *}"; }
record_digest() {
 [ "$report" = yes ] || return 0
 measured=$(digest "$2") || blocked "cannot measure $1"
 printf 'identity\t%s-sha256\t%s\n' "$1" "$measured" >> "$w/identities"
}
copy_manifest() {
 [ -f "$1" ] && [ ! -L "$1" ] && cp "$1" "$2"
}
prefix=
case "$1" in
 --manifest) copy_manifest "$2" "$w/manifest" || blocked 'cannot read the manifest';;
 --package)
  [ -f "$2" ] && [ ! -L "$2" ] || blocked 'cannot read the package'
  if [ "$report" = yes ];then package_before=$(digest "$2") || blocked 'cannot measure the package';fi
  sh "$SELF/pkg_read.sh" manifest "$2" "$w/manifest" || blocked 'cannot read a unique package manifest'
  if [ "$report" = yes ];then
   package_after=$(digest "$2") || blocked 'cannot remeasure the package'
   [ ! -L "$2" ] && [ "$package_before" = "$package_after" ] || blocked 'the package changed during measurement'
   printf 'identity\tpackage-sha256\t%s\n' "$package_before" >> "$w/identities"
  fi;;
 --installed-prefix)
  prefix=$(CDPATH='' cd "$2" && pwd -P) || blocked 'cannot resolve the installed product prefix'
  [ -d "$prefix/clang22" ] && [ ! -L "$prefix/clang22" ] &&
    copy_manifest "$prefix/clang22/mavergreen.plist" "$w/manifest" || blocked 'cannot read a physical installed clang22 manifest';;
esac
record_digest clang22-manifest "$w/manifest"
reader=$(sh "$SELF/fetch_stevedore.sh") || blocked 'cannot find the pinned plist reader'
manifest_identity() {
 actual_product=$("$reader" plist get "$1" product) || blocked "$2 manifest lacks a product"
 actual_identifier=$("$reader" plist get "$1" identifier) || blocked "$2 manifest lacks an identifier"
 expected=$(sh "$SELF/product-name.sh" identifier "$2") || blocked "cannot read the registered $2 identity"
 [ "$actual_product" = "$2" ] && [ "$actual_identifier" = "$expected" ]
}
manifest_identity "$w/manifest" clang22 || blocked 'the clang22 manifest identity does not match its registry entry'
"$reader" plist xml1 "$w/manifest" > "$w/canonical" || blocked 'cannot read the manifest plist'
# spec: tests/policy-toolchain-sdk-dependencies-test.sh -- numeric dictionary keys are not unconditional array entries.
if ! awk '
 pending { if($0!="\t<array>" && $0!="\t<array/>")bad=1; pending=0 }
 $0=="\t<key>requires</key>" { keys++; pending=1 }
 END { exit (keys>1 || pending || bad) ? 1 : 0 }
' "$w/canonical";then
 reject 'clang22 unconditional dependencies must be an array'
 finish "$status"
fi
if ! mavergreen_requires "$reader" "$w/manifest" "$w/requires-error" > "$w/requires";then
 reject "invalid unconditional clang22 dependencies$(cat "$w/requires-error")"
 finish "$status"
fi
check_installed_sdk() {
 installed=$prefix/$sdk
 if [ ! -d "$installed" ] || [ -L "$installed" ] ||
    ! copy_manifest "$installed/mavergreen.plist" "$w/sdk-manifest";then
  reject "$sdk has no physical installed product manifest"
  return 0
 fi
 record_digest "$sdk-manifest" "$w/sdk-manifest"
 if ! manifest_identity "$w/sdk-manifest" "$sdk";then
  reject "$sdk manifest does not match its registry entry"
  return 0
 fi
 installed_version=$("$reader" plist get "$w/sdk-manifest" version) || blocked "$sdk manifest lacks a version"
 order=$(mavergreen_vercmp "$installed_version" "${floor:-$installed_version}") || blocked "cannot order the installed $sdk version $installed_version"
 [ "$order" -ge 0 ] || reject "$sdk version $installed_version is below required $floor"
 sdk_root=$installed/SDKs/$directory
 settings=$sdk_root/SDKSettings.json
 if [ -L "$installed/SDKs" ] || [ -L "$sdk_root" ] || [ ! -f "$settings" ] || [ -L "$settings" ];then
  reject "$sdk SDKSettings.json is missing from its physical SDK directory"
  return 0
 fi
 copy_manifest "$settings" "$w/sdk-settings" || blocked "cannot read $sdk SDKSettings.json"
 record_digest "$sdk-settings" "$w/sdk-settings"
 awk -v source="$settings" -f "$SELF/policy/structured/json-library.awk" \
  -f "$SELF/policy/structured/json.awk" "$w/sdk-settings" > "$w/sdk-nodes" || blocked "cannot read $sdk SDKSettings.json"
 if ! awk -F '\t' -v version="$sdk_version" '
  $1=="scalar" && $2=="$/CanonicalName" && $3=="string" && $4=="macosx" version { name=1 }
  $1=="scalar" && $2=="$/Version" && $3=="string" && $4==version { matched_version=1 }
  END { exit !(name && matched_version) }
 ' "$w/sdk-nodes";then
  reject "$sdk SDKSettings.json does not identify macosx$sdk_version"
 fi
}
for arch in x86_64 arm64;do
 pin=$(shipyard_sdk_pin "$arch") || blocked "cannot read the SDK pin for $arch"
 directory=${pin##* };sdk_version=${directory#MacOSX};sdk_version=${sdk_version%.sdk}
 sdk=$(shipyard_sdk_short "$sdk_version") || blocked "invalid SDK version pin for $arch"
 count=0;floor=
 while IFS= read -r spec;do
  [ "${spec%%>=*}" = "$sdk" ] || continue
  count=$((count + 1))
  case "$spec" in
   *'>='*)
    floor=${spec#*>=}
    if ! mavergreen_vercmp "$floor" "$floor" >/dev/null;then
     reject "$sdk declares an unorderable minimum version $floor"
     floor=
    fi;;
  esac
 done < "$w/requires"
 [ "$count" = 1 ] || reject "clang22 must require exactly one $sdk for every host"
 [ -z "$prefix" ] || check_installed_sdk
done
finish "$status"
