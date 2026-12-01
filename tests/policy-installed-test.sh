#!/bin/sh
# platform: host-agnostic
# spec: CMakeLists.txt policy install component and scripts/shipyard-check-launcher.sh -- installed policy is self-contained.
set -eu
root="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$root/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-installed.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: policy-installed: %s\n' "$*" >&2; exit 1; }
ln -s "$root" "$w/source"
cmake -S "$w/source" -B "$w/build" -DSHIPYARD_FULL_VERSION=1.2.3 > "$w/configure.log" 2>&1 || { cat "$w/configure.log"; fail configure; }
prefix="$w/custom prefix"
cmake --install "$w/build" --prefix "$prefix" --component policy > "$w/install.log" 2>&1 || { cat "$w/install.log"; fail install; }
rm "$w/source"
[ -x "$prefix/bin/shipyard-check" ] || fail 'the command must actually be installed'
"$prefix/bin/shipyard-check" --list > "$w/list" || fail 'installed policy cannot list coverage without a source alias'
grep -q 'version-untracked.*implemented' "$w/list" || fail 'implemented rule not shipped'
policy_fixture "$w/product"
"$prefix/bin/shipyard-check" --root "$w/product" --format records > "$w/installed" || fail 'installed entry point failed'
sh "$root/scripts/policy-check.sh" --root "$w/product" --format records > "$w/source-report" || fail 'source entry point failed'
for mode in installed source-report; do
 awk -F '\t' '$1=="result" {print $2 "\t" $3 "\t" $4} $1=="summary" {for(i=3;i<=NF;i++)printf "%s%s",$i,(i==NF?"\n":"\t")}' "$w/$mode" > "$w/$mode.semantic"
done
cmp -s "$w/installed.semantic" "$w/source-report.semantic" || fail 'installed and source rules disagree'
mkdir "$w/farm"; ln -s "$prefix/bin/shipyard-check" "$w/farm/shipyard-check"
"$w/farm/shipyard-check" --root "$w/product" > /dev/null || fail 'link-farm invocation failed'
rm "$prefix/share/cmake/MavericksShipyard/scripts/policy/registry.tsv"
rc=0; "$prefix/bin/shipyard-check" --list > /dev/null 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || fail 'missing installed data must block, not fall back to source'
printf 'PASS: policy-installed\n'
