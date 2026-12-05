#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-product-display-identity-test.sh -- compare the functional identity of two packaged display variants.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/standalone-tree.sh"
[ "$#" = 3 ] && [ -f "$2" ] && [ ! -L "$2" ] && [ -f "$3" ] && [ ! -L "$3" ] || {
 printf '%s\n' 'usage: product-display-identity.sh PRODUCT BEFORE_PKG AFTER_PKG' >&2;exit 2;
}
product=$1
w=$(mktemp -d "${TMPDIR:-/tmp}/product-display-identity.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'product-display-identity: %s\n' "$1" >&2;exit 2; }
fail() { printf 'product-display-identity: %s\n' "$1" >&2;exit 1; }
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
capture() {
 side=$1;package=$2
 case "$package" in /*);;*)package=$PWD/$package;;esac
 cp "$package" "$w/$side.pkg" || blocked "cannot capture the $side package"
 hash "$w/$side.pkg" > "$w/$side.digest" || blocked "cannot identify the $side package bytes"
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
capture before "$2"
capture after "$3"
cmp -s "$w/before.feed" "$w/after.feed" || fail 'the registered updater feed was added or removed'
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
