#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-product-display-identity-test.sh -- compare the functional identity of two packaged display variants.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/standalone-tree.sh"
layout=0
if [ "${1:-}" = --layout-retirement ];then layout=1;shift;fi
[ "$#" = 3 ] && [ -f "$2" ] && [ ! -L "$2" ] && [ -f "$3" ] && [ ! -L "$3" ] || {
 printf '%s\n' 'usage: product-display-identity.sh [--layout-retirement] PRODUCT BEFORE_PKG AFTER_PKG' >&2;exit 2;
}
product=$1
w=$(mktemp -d "${TMPDIR:-/tmp}/product-display-identity.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'product-display-identity: %s\n' "$1" >&2;exit 2; }
fail() {
 printf 'product-display-identity: %s\n' "$1" >&2
 if [ "$layout" = 1 ];then layout_report fail "$1";fi
 exit 1
}
registry() { sh "$SELF/product-name.sh" "$1" "$product"; }
identifier=$(registry identifier) || blocked 'the product is unregistered'
updater=$(registry updater-app) && updater_id=$(registry updater-bundle-id) &&
 label=$(registry agent-label) && expected_feed=$(registry feed) || blocked 'cannot resolve updater registry identity'
agent=Library/LaunchAgents/$label.plist
reader=$(sh "$SELF/fetch_stevedore.sh") || blocked 'the pinned plist reader is unavailable'
prefix=usr/local/mavergreen/$product
hash() { shasum -a 256 < "$1" > "$w/hash" && read -r sha other < "$w/hash" && printf '%s\n' "$sha"; }
read_field() {
 shipyard_standalone_real_parents "$tree" "$1" && [ -f "$tree/$1" ] && [ ! -L "$tree/$1" ] &&
  "$reader" plist get "$tree/$1" "$2" 2>/dev/null
}
# spec: tests/policy-product-display-identity-test.sh -- keep exact installed predecessor paths for retirement decisions.
layout_catalog() {
 awk -v prefix="./$prefix/" '
   index($0,prefix "bin/")==1 || index($0,prefix "sbin/")==1 ||
   index($0,prefix "libexec/")==1 || /^[.]\/(Applications|Library)\// {print}
 ' "$w/$side.paths" > "$w/$side.selected" || exit 2
 while IFS= read -r entry;do
   if [ -L "$tree/$entry" ];then kind=symlink
   elif [ -f "$tree/$entry" ] && [ -x "$tree/$entry" ];then kind=executable
   elif [ -f "$tree/$entry" ];then kind=file
   else blocked "cannot classify the installed $side path";fi
   printf '%s\t%s\n' "${entry#./}" "$kind"
 done < "$w/$side.selected" > "$w/$side.literal"
 sort "$w/$side.literal" > "$w/$side.sorted"
}
layout_report() {
 verdict=$1;message=$(printf '%s' "$2" | sh "$SELF/policy/format.sh" encode) || exit 2
 before_layout=-;after_layout=-;removed=-;before_count=-;after_count=-
 if [ -f "$w/before.sorted" ];then
   before_layout=$(hash "$w/before.sorted") || exit 2
   before_count=$(awk 'END{print NR+0}' "$w/before.sorted") || exit 2
 fi
 if [ -f "$w/after.sorted" ];then
   after_layout=$(hash "$w/after.sorted") || exit 2
   after_count=$(awk 'END{print NR+0}' "$w/after.sorted") || exit 2
 fi
 if [ -f "$w/removed" ];then removed=$(hash "$w/removed") || exit 2;fi
 {
   printf 'schema\tshipyard-policy/v1\nidentity\tscope\tpackaged-predecessor-functional-paths\nidentity\texecution-authority\tnone\n'
   printf 'identity\tbefore-pkg-sha256\t%s\nidentity\tafter-pkg-sha256\t%s\n' "$(cat "$w/before.digest")" "$(cat "$w/after.digest")"
   printf 'identity\tbefore-paths-sha256\t%s\nidentity\tafter-paths-sha256\t%s\nidentity\tremoved-paths-sha256\t%s\n' "$before_layout" "$after_layout" "$removed"
   printf 'identity\tbefore-path-count\t%s\nidentity\tafter-path-count\t%s\n' "$before_count" "$after_count"
   if [ -s "$w/removed" ];then
     tab=$(printf '\t')
     while IFS="$tab" read -r installed_path entry_kind;do
       subject=$(printf '%s' "$installed_path" | sh "$SELF/policy/format.sh" encode) || exit 2
       printf 'result\tlayout-retirement\tfail\t%s\tpredecessor %s was removed or changed kind\tdeclare the supported predecessor scope and a retirement plan with an exit\n' "$subject" "$entry_kind"
     done < "$w/removed"
   elif [ "$verdict" != fail ];then
     printf 'result\tlayout-retirement\t%s\t%s\t%s\t-\n' "$verdict" "$product" "$message"
   else
     printf 'result\tlayout-retirement\tfail\t%s\t%s\tdeclare the supported predecessor scope and a retirement plan with an exit\n' "$product" "$message"
   fi
 } > "$w/report"
 awk 'END{printf "end\t%d\n", NR-1}' "$w/report" >> "$w/report"
 sh "$SELF/policy/format.sh" validate "$w/report" || exit 2
 cat "$w/report"
}
freeze_package() {
 package=$2
 case "$package" in /*);;*)package=$PWD/$package;;esac
 cp "$package" "$w/$1.pkg" || blocked "cannot capture the $1 package"
 hash "$w/$1.pkg" > "$w/$1.digest" || blocked "cannot identify the $1 package bytes"
}
capture() {
 side=$1
 sh "$SELF/pkg_read.sh" volume "$w/$side.pkg" "$w/$side-tree" --manifest-origins > "$w/$side.origins" ||
  blocked "cannot measure the $side installed namespace"
 tree=$w/$side-tree
 manifest=$prefix/mavergreen.plist
 awk -F '\t' -v path="$prefix/mavergreen.plist" -v id="$identifier" '
  $1=="origin" {n++;if($2!=path || $3!=id || $5!="file")bad=1}
  END{exit n!=1 || bad}
 ' "$w/$side.origins" || fail "the $side package does not install exactly its registered product manifest"
 got_product=$(read_field "$manifest" product) && got_id=$(read_field "$manifest" identifier) &&
  feed=$(read_field "$manifest" appcast) || blocked "cannot read the $side functional manifest fields"
 [ "$got_product:$got_id" = "$product:$identifier" ] || fail "the $side product and installed identifier differ from the registry"
 if [ -n "$feed" ];then
  [ "$feed" = "$expected_feed" ] || fail "the $side package points at a different updater feed"
  got_bundle=$(read_field "$updater/Contents/Info.plist" CFBundleIdentifier) &&
   got_label=$(read_field "$agent" Label) &&
   got_feed=$(read_field "$updater/Contents/Info.plist" SUFeedURL) || fail "the $side registered updater or LaunchAgent is missing"
  [ "$got_bundle:$got_label:$got_feed" = "$updater_id:$label:$expected_feed" ] || fail "the $side updater bundle or LaunchAgent identity differs"
 fi
 printf '%s\n' "$feed" > "$w/$side.feed"
 (cd "$tree" && find . \( -type f -o -type l \) -print) > "$w/$side.paths" || blocked "cannot enumerate the $side paths"
 if [ "$layout" = 1 ];then layout_catalog;return;fi
 awk -v prefix="./$prefix/" '
  index($0,prefix "bin/")==1 || index($0,prefix "sbin/")==1 ||
  index($0,prefix "libexec/")==1 || /^\.\/Library\/Launch(Agents|Daemons)\// ||
  /\/Contents\/(MacOS|Helpers|Library\/LoginItems)\// || /[.]icns$/ {
   sub(/^\.\/Applications\/[^\/]+[.]app\//, "./Applications/<display>.app/")
   print
  }
 ' "$w/$side.paths" > "$w/$side.functional" || exit 2
 sed -n '/[.]app\/Contents\/Info[.]plist$/p' "$w/$side.paths" > "$w/$side.bundles"
 while IFS= read -r installed_plist;do
  plist=${installed_plist#./}
  bundle_id=$(read_field "$plist" CFBundleIdentifier) &&
   executable=$(read_field "$plist" CFBundleExecutable) || blocked "cannot read the $side bundle identity at $plist"
  stable_path=$(printf '%s\n' "$plist" | sed 's|^Applications/[^/]*[.]app/|Applications/<display>.app/|')
  printf '%s\t%s\t%s\n' "$stable_path" "$bundle_id" "$executable" >> "$w/$side.functional"
 done < "$w/$side.bundles"
 sort "$w/$side.functional" > "$w/$side.sorted"
}
freeze_package before "$2"
freeze_package after "$3"
capture before
capture after
cmp -s "$w/before.feed" "$w/after.feed" || fail 'the registered updater feed was added or removed'
if [ "$layout" = 1 ];then
 if [ ! -s "$w/before.sorted" ];then layout_report not-applicable 'the predecessor package has no measured installed paths';exit 0;fi
 comm -23 "$w/before.sorted" "$w/after.sorted" > "$w/removed" || blocked 'cannot compare installed predecessor paths'
 [ ! -s "$w/removed" ] || fail 'the proposed package removes installed predecessor paths'
 layout_report pass 'all measured predecessor paths remain present'
 exit 0
fi
if ! cmp -s "$w/before.sorted" "$w/after.sorted";then
 printf '%s\n' 'product-display-identity: functional installed paths changed' >&2
 diff -u "$w/before.sorted" "$w/after.sorted" >&2 || :
 exit 1
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tpackaged-display-variants\nidentity\texecution-authority\tnone\n'
 printf 'identity\tbefore-pkg-sha256\t%s\nidentity\tafter-pkg-sha256\t%s\n' "$(cat "$w/before.digest")" "$(cat "$w/after.digest")"
 printf 'result\tidentifier-stable\tpass\t%s\tregistered identity and measured functional paths agree\t-\nend\t5\n' "$product"
} > "$w/report"
sh "$SELF/policy/format.sh" validate "$w/report" || exit 2
cat "$w/report"
