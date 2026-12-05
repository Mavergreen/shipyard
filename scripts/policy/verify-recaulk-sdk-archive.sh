#!/bin/sh
# platform: host-agnostic -- read the exact reviewed archive using the portable package and Mach-O readers.
# spec: tests/policy-recaulk-sdk-archive-test.sh -- compare the final packaged archive with the exact tagged SDK export inventory.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
. "$scripts/lib/mach-nm.sh"
. "$scripts/lib/standalone-tree.sh"
blocked() { printf 'verify-recaulk-sdk-archive: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
pin() { awk -F '\t' -v key="$1" '$1==key && NF==2 && length($2)==64 && $2!~/[^a-f0-9]/ {n++;print $2} END{exit n!=1}' "$2"; }
[ "$#" = 3 ] || blocked 'usage: verify-recaulk-sdk-archive.sh PACKAGE SDK_EXPORT_LIST NEW_REPORT'
package=$1;sdk_list=$2;out=$3
[ "${package##*/}" = recaulk-20261201.1.pkg ] || blocked 'select the reviewed Recaulk 20261201.1 package'
[ -f "$package" ] && [ ! -L "$package" ] && [ -f "$sdk_list" ] && [ ! -L "$sdk_list" ] ||
  blocked 'select regular package and SDK inventory bytes'
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
out=$parent/$(basename "$out")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
package_sha=$(pin package-sha256 "$here/recaulk-physical-release.pins") || blocked 'cannot select the reviewed Recaulk package digest'
sdk_sha=$(pin sdk-export-list-sha256 "$here/recaulk-sdk-archive.pins") || blocked 'cannot select the reviewed SDK inventory digest'
shadow_sha=$(pin tagged-image-local-shadows-sha256 "$here/recaulk-sdk-archive.pins") || blocked 'cannot select the tagged source declaration digest'
w=$(mktemp -d "${TMPDIR:-/tmp}/recaulk-sdk-archive.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
cp "$package" "$w/recaulk.pkg" && cp "$sdk_list" "$w/sdk" || blocked 'cannot freeze the review inputs'
[ "$(digest "$w/recaulk.pkg")" = "$package_sha" ] || blocked 'package SHA-256 differs from the reviewed release'
[ "$(digest "$w/sdk")" = "$sdk_sha" ] || blocked 'SDK export inventory differs from the reviewed 10.9 readback'
sh "$scripts/pkg_read.sh" volume "$w/recaulk.pkg" "$w/volume" || blocked 'cannot reconstruct the package payload'
prefix=usr/local/mavergreen/recaulk
archive=$prefix/lib/librecaulk.a
shadows=$prefix/share/recaulk/image-local-shadows.txt
packaged=$prefix/share/recaulk/system-overrides.txt
for file in "$archive" "$shadows" "$packaged";do
  shipyard_standalone_real_parents "$w/volume" "$file" && [ -f "$w/volume/$file" ] && [ ! -L "$w/volume/$file" ] ||
    blocked 'cannot read the physical packaged archive and symbol declarations'
done
[ "$(digest "$w/volume/$shadows")" = "$shadow_sha" ] || blocked 'packaged hidden exceptions differ from the tagged source declarations'
nm=$(shipyard_mach_tool nm) || blocked 'cannot select the Mach-O symbol reader'
cp "$w/volume/$archive" "$w/librecaulk.a" || blocked 'cannot retain the selected archive'
(cd "$w" && "$nm" -gU -m -A librecaulk.a) > "$w/symbols" || blocked 'cannot read the defined external symbols'
status=0
awk -f "$here/recaulk-sdk-archive.awk" "$w/sdk" "$w/volume/$shadows" "$w/volume/$packaged" "$w/symbols" > "$w/observations" || status=$?
[ "$status" -le 1 ] || blocked 'cannot measure the complete archive overlaps and metadata'
cmp -s "$package" "$w/recaulk.pkg" && cmp -s "$sdk_list" "$w/sdk" || blocked 'review inputs changed during measurement'
archive_sha=$(digest "$w/librecaulk.a") && disclosures_sha=$(digest "$w/volume/$packaged") || blocked 'cannot hash the measured archive and disclosures'
verdict=pass;next=-
if [ "$status" = 1 ];then verdict=fail;next='inspect the rejected definitions and disclosures';fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tscope\treleased-recaulk-20261201.1-x86_64-archive-sdk-overlap\n'
  printf 'identity\tpackage-sha256\t%s\nidentity\tarchive-sha256\t%s\nidentity\tsdk-export-list-sha256\t%s\n' "$package_sha" "$archive_sha" "$sdk_sha"
  printf 'identity\ttagged-image-local-shadows-sha256\t%s\nidentity\tpackaged-system-overrides-sha256\t%s\n' "$shadow_sha" "$disclosures_sha"
  sort "$w/observations"
  printf 'result\trecaulk-no-sdk-symbol\t%s\tlibrecaulk.a\treviewed tagged SDK export inventory and packaged archive\t%s\n' "$verdict" "$next"
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the archive review report'
pending=$(mktemp "$out.pending.XXXXXX") || blocked 'cannot stage the new report'
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the read-only review report'
exit "$status"
