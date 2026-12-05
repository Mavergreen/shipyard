#!/bin/sh
# platform: host-agnostic -- review separate staged alternate-volume states without performing an uninstall.
# spec: tests/mavergreen-uninstall-root-test.sh -- bind an actual helper run's selected pre-manifest and compare complete retained files and links against the expected cleanup state.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
. "$scripts/lib/standalone-tree.sh"
blocked() { printf 'verify-uninstall-final-state: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
[ "$#" = 6 ] || blocked 'usage: verify-uninstall-final-state.sh PRODUCT BEFORE_ROOT EXPECTED_ROOT AFTER_ROOT PRE_MANIFEST_SHA256 NEW_REPORT'
product=$1;expected_manifest=$5;out=$6
case "$product" in ''|[!a-z0-9]*|*[!a-z0-9-]*)blocked 'select a registered product short name';;esac
case "$expected_manifest" in ''|*[!a-f0-9]*)blocked 'invalid pre-uninstall manifest digest';;esac
[ "${#expected_manifest}" = 64 ] || blocked 'invalid pre-uninstall manifest digest'
staged_root() {
  [ -d "$1" ] && [ ! -L "$1" ] || return 2
  physical=$(CDPATH='' cd "$1" && pwd -P) || return 2
  [ "$physical" != / ] && printf '%s\n' "$physical"
}
separate() {
  case "$1/" in "$2/"*) return 1;;esac
  case "$2/" in "$1/"*) return 1;;esac
}
before=$(staged_root "$2") && expected=$(staged_root "$3") && after=$(staged_root "$4") || blocked 'select three physical alternate-volume roots'
separate "$before" "$expected" && separate "$before" "$after" && separate "$expected" "$after" ||
  blocked 'the three staged roots must be separate directories'
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
for root in "$before" "$expected" "$after";do
  case "$parent/" in "$root/"*)blocked 'keep the report outside the measured roots';;esac
done
out=$parent/$(basename "$out")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
w=$(mktemp -d "$parent/.uninstall-final-state.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT

managed=usr/local/mavergreen
manifest=$managed/$product/mavergreen.plist
shipyard_standalone_real_parents "$before" "$manifest" && [ -f "$before/$manifest" ] && [ ! -L "$before/$manifest" ] ||
  blocked 'cannot find the physical pre-uninstall manifest'
cp "$before/$manifest" "$w/manifest" || blocked 'cannot read the pre-uninstall manifest'
[ "$(digest "$w/manifest")" = "$expected_manifest" ] || blocked 'pre-uninstall manifest digest differs'
identifier=$(sh "$scripts/product-name.sh" identifier "$product") || blocked 'cannot read the registered product identity'
reader=$(sh "$scripts/fetch_stevedore.sh") || blocked 'cannot locate the pinned manifest reader'
before_product=$("$reader" plist get "$w/manifest" product) && before_id=$("$reader" plist get "$w/manifest" identifier) &&
  version=$("$reader" plist get "$w/manifest" version) || blocked 'cannot read the pre-uninstall installation identity'
[ "$before_product:$before_id" = "$product:$identifier" ] || blocked 'the pre-uninstall manifest differs from the selected product'
case "$version" in ''|*[!A-Za-z0-9._+-]*)blocked 'invalid pre-uninstall product version';;esac

retains_product() {
  for path in "$managed/$product" "$managed/var/$product" "$managed/var/mavergreen/slimmed/$product";do
    if [ -e "$1/$path" ] || [ -L "$1/$path" ];then return 0;fi
  done
  return 1
}
retains_product "$expected" && blocked 'expected cleanup state still contains selected product files or state'
snapshot() (
  cd "$1" || exit 2
  find . ! -type d ! -type f ! -type l -print > "$w/special" || exit 2
  [ ! -s "$w/special" ] || exit 2
  find . \( -type f -o -type l \) -print > "$w/leaves" || exit 2
  if [ -s "$w/leaves" ];then
    TMPDIR="$w" sh "$here/snapshot.sh" --tree --root "$1" --out "$w/$2.tree" || exit 2
  else
    printf 'schema\tshipyard-policy/v1\nidentity\tmode\ttree\nend\t1\n' > "$w/$2.tree"
  fi
  # spec: scripts/mavergreen.sh -- check the bundle directory types removed by the uninstall operation even if a retained bundle is empty.
  find . -type d \( -name '*.app' -o -name '*.kext' -o -name '*.prefPane' -o -name '*.plugin' -o \
    -name '*.bundle' -o -name '*.framework' -o -name '*.jdk' \) -print0 > "$w/bundles0" || exit 2
  xargs -0 sh -c '
    format=$1;shift
    for path do
      printf "%s" "$path" | sh "$format" encode || exit 2
      printf "\n"
    done
  ' sh "$here/format.sh" < "$w/bundles0" > "$w/bundles" || exit 2
  sort "$w/bundles" > "$w/$2.bundles"
)
snapshot "$before" before && snapshot "$expected" expected && snapshot "$after" after ||
  blocked 'cannot measure the staged file, link and bundle inventories'
cmp -s "$w/manifest" "$before/$manifest" || blocked 'the pre-uninstall manifest changed during review'

status=0;verdict=pass;next=-
detail='staged filesystem matches the expected cleanup state'
if retains_product "$after";then
  status=1;detail='the selected product tree, private state or slim marker remains'
elif ! cmp -s "$w/expected.tree" "$w/after.tree";then
  status=1;detail='retained file paths, modes, bytes or links differ from the expected cleanup state'
elif ! cmp -s "$w/expected.bundles" "$w/after.bundles";then
  status=1;detail='retained bundle directories differ from the expected cleanup state'
fi
if [ "$status" = 1 ];then verdict=fail;next='inspect the staged cleanup and preserved files';fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tscope\talternate-volume-filesystem\n'
  printf 'identity\tproduct\t%s\nidentity\tproduct-version\t%s\nidentity\tpre-uninstall-manifest-sha256\t%s\n' "$product" "$version" "$expected_manifest"
  for phase in before expected after;do
    files_sha=$(digest "$w/$phase.tree") && bundles_sha=$(digest "$w/$phase.bundles") || blocked 'cannot hash the staged evidence'
    printf 'identity\t%s-tree-sha256\t%s\nidentity\t%s-bundles-sha256\t%s\n' "$phase" "$files_sha" "$phase" "$bundles_sha"
  done
  printf 'result\tuninstall-complete\t%s\t%s\t%s\t%s\n' "$verdict" "$product" "$detail" "$next"
  printf 'end\t12\n'
} > "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the staged cleanup report'
pending=$(mktemp "$out.pending.XXXXXX") || blocked 'cannot stage the new report'
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the final-state report'
exit "$status"
