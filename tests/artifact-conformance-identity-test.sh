#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- package, top-level bundle and launchd identities each have a measured result.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/conformance-identity.XXXXXX")
trap 'rm -rf "$w"' EXIT
check() {
 want=$1;shift
 {
  printf 'expected 1.2-mavericks.1\n'
  printf '%s\n' "$@"
  printf 'end-of-facts\n'
 } > "$w/facts"
 rm -f "$w/report"
 rc=0
 sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/report" \
  < "$w/facts" > "$w/out" 2> "$w/error" || rc=$?
 [ "$want" = "$rc" ] || { printf 'FAIL: conformance returned %s, expected %s\n' "$rc" "$want"; cat "$w/out" "$w/error"; exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/report" ];else sh "$here/scripts/policy/format.sh" validate "$w/report";fi
}
expect() {
 awk -F '\t' -v id="$1" -v result="$2" '$1=="result" && $2==id {n++;if($3!=result)bad=1} END{exit !(n==1 && !bad)}' "$w/report" ||
  { printf 'FAIL: expected %s %s\n' "$1" "$2"; cat "$w/report"; exit 1; }
}
check 0 'asset readme 10'
expect identifier not-applicable
expect bundle-id not-applicable
expect launchd-label not-applicable
expect base not-applicable
expect repository not-applicable
expect manifest not-applicable

pkg='pkg widget.pkg 1.2-mavericks.1 10.9.5 dev.mavergreen.widget'
bundle='bundle widget.pkg Applications/Widget.app dev.mavergreen.widget'
agent='launchd widget.pkg Library/LaunchAgents/dev.mavergreen.widget.plist dev.mavergreen.widget'
check 0 "$pkg" "$bundle" "$agent"
expect identifier pass
expect bundle-id pass
expect launchd-label pass

check 1 'pkg widget.pkg 1.2-mavericks.1 10.9.5 org.upstream.widget' \
 'bundle widget.pkg Applications/Widget.app org.upstream.widget' \
 'launchd widget.pkg Library/LaunchAgents/wrong.plist dev.mavergreen.widget'
expect identifier fail
expect bundle-id fail
expect launchd-label fail

check 0 'pkg widget.pkg 1.2-mavericks.1 10.9.5 org.upstream.widget' "$bundle" "$agent" \
 'deviation identifier:widget.pkg Upstream installer identity retained'
expect identifier exempt-with-record
expect bundle-id pass
expect launchd-label pass
check 2 'pkg widget.pkg 1.2-mavericks.1 10.9.5 org.upstream.widget' \
 'deviation identifier Unscoped package identity deviation'
check 2 'pkg widget.pkg 1.2-mavericks.1 10.9.5 org.upstream.widget' \
 'deviation identifier:** Blanket package identity deviation'
manifest='manifest widget.pkg widget dev.mavergreen.widget widget
manifest-appcast widget.pkg none
manifest-line widget.pkg none
registered widget dev.mavergreen.widget widget
installs widget.pkg usr/local/mavergreen/widget/mavergreen.plist
manifest-origin widget.pkg usr/local/mavergreen/widget/mavergreen.plist dev.mavergreen.widget / file
deviation no-standalone:widget Installer integration is the product'
base='component widget.pkg dev.mavergreen.base'
component='component widget.pkg dev.mavergreen.widget'
check 0 "$pkg" "$manifest" "$base" "$component" 'repository another-owner/widget'
expect base pass
expect repository pass
expect manifest pass
check 1 "$pkg" "$manifest" "$component" "$base" 'repository Mavergreen/different'
expect base fail
expect repository fail
check 0 "$pkg" "$manifest" "$component" "$base" 'repository Mavergreen/different' \
 'deviation base:widget.pkg Custom prerequisite component owns the bootstrap' \
 'deviation repository:widget.pkg This exact package is mirrored from another release'
expect base exempt-with-record
expect repository exempt-with-record
installed_bundle='installs widget.pkg Applications/Widget.app/Contents/Info.plist'
check 0 "$pkg" "$manifest" "$base" "$component" "$installed_bundle" \
 'manifest-outside widget.pkg Applications/Widget.app'
expect manifest-outside-complete pass
check 1 "$pkg" "$manifest" "$base" "$component" "$installed_bundle" \
 'manifest-outside widget.pkg Applications/Widget.app/Contents/Info.plist'
expect manifest-outside-complete fail
check 1 "$pkg" "$manifest" "$base" "$component" "$installed_bundle" \
 'manifest-outside widget.pkg Applications/Widget.app' \
 'manifest-outside widget.pkg Applications/Widget.app'
expect manifest-outside-complete fail
x86='macho widget.pkg usr/local/mavergreen/widget/bin/widget x86_64 EXECUTE 10.9 10.9 aa'
arm='macho widget.pkg usr/local/mavergreen/widget/bin/widget arm64 EXECUTE 11.0 11.3 bb'
arm_scope='deviation arm64:usr/local/mavergreen/widget/bin/widget developers need the tool on Apple Silicon'
object='macho widget.pkg usr/local/mavergreen/widget/lib/widget.o x86_64 OBJECT - - cc'
check 0 "$pkg" "$x86" "$arm" "$arm_scope" "$object"
expect sdk-pin pass
awk -F '\t' '$1=="result" && $2=="sdk-pin" && $5~/^2 measured subjects; 1 slices without usable SDK metadata$/ {found=1} END{exit !found}' "$w/report"
check 0 "$pkg" "$object"
expect sdk-pin not-applicable
check 1 "$pkg" "$x86" "${arm%11.3 bb}26.0 bb" "$arm_scope"
expect sdk-pin fail
check 0 "$pkg" "$x86" "${arm%11.3 bb}26.0 bb" "$arm_scope" \
 'deviation sdk-pin:usr/local/mavergreen/widget/bin/widget third-party arm64 toolchain stamp'
expect sdk-pin exempt-with-record
printf 'PASS: artifact-conformance-identity\n'
