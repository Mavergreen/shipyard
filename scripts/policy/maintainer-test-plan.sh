#!/bin/sh
# platform: host-agnostic
# usage: maintainer-test-plan.sh --root ROOT --previous COMMIT|none --release COMMIT --out NEW_REPORT
# spec: tests/policy-maintainer-impact-test.sh -- bind required host suites to a released source change and its immutable test catalog.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 8 ] && [ "$1" = --root ] && [ "$3" = --previous ] && [ "$5" = --release ] && [ "$7" = --out ] || exit 2
root=$(sh "$SELF/repository-root.sh" "$2") || exit 2
previous=$4;release=$6
[ -n "$8" ] && [ ! -e "$8" ] && [ ! -L "$8" ] || exit 2
parent=$(CDPATH='' cd "$(dirname "$8")" && pwd -P) || exit 2
out=$parent/$(basename "$8")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-test-plan.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
fail() { printf 'maintainer-test-plan: %s\n' "$1" >&2;exit 2; }
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
commit_available() {
 case "${#1}" in 40|64);;*)fail 'use immutable commit IDs';;esac
 case "$1" in *[!0-9a-f]*)fail 'use immutable commit IDs';;esac
 [ "$(git_read rev-parse --verify "$1^{commit}")" = "$1" ] || fail 'commit is unavailable'
}
commit_available "$release"
# spec: CMakeLists.txt and scripts/package-pkg.sh install the native modules, scripts, tools, pins and updater.
#       The publish workflow and on-box catalog can change the installed or tested output.
if [ "$previous" = none ];then
 git_read ls-tree -r --name-only "$release" > "$w/paths" || fail 'initial release paths are unavailable'
else
 commit_available "$previous"
 git_read ancestor "$previous" "$release" || fail 'previous release is not an ancestor of the selected release'
 git_read diff --name-only --no-renames "$previous" "$release" -- > "$w/paths" ||
  fail 'release paths cannot be compared'
fi
awk '
 {
  path=$0;sub(/^"/,"",path);sub(/"$/,"",path)
  if(path~/^(components|scripts|tools|updater)\// ||
     path~/^[^\/]+[.]cmake([.]in)?$/ ||
     path~/^(CMakeLists[.]txt|default[.]json|mavericks-presets[.]json|UPSTREAM_VERSION|tests\/maintainer-tests)$/ ||
     path~/^[.]github\/workflows\/(release|publish-release)[.]ya?ml$/)print
 }
' "$w/paths" > "$w/impact"
sort -u "$w/impact" > "$w/changed"
shasum -a 256 < "$w/changed" > "$w/hash" || exit 2
read -r changed_sha remainder < "$w/hash" || exit 2
printf 'schema\tshipyard-policy/v1\nidentity\tscope\tmaintainer-test-plan\nidentity\texecution-authority\tnone\nidentity\tprevious-commit\t%s\nidentity\trelease-commit\t%s\nidentity\tmaintainer-impact-sha256\t%s\n' \
 "$previous" "$release" "$changed_sha" > "$w/report"
status=0
if [ -s "$w/changed" ];then
 git_read show "$release:tests/maintainer-tests" > "$w/catalog" || fail 'released maintainer test catalog is unavailable'
 shasum -a 256 < "$w/catalog" > "$w/hash" || exit 2
 read -r catalog_sha remainder < "$w/hash" || exit 2
 printf 'identity\tmaintainer-catalog-sha256\t%s\n' "$catalog_sha" >> "$w/report"
 while IFS= read -r path;do
  subject=$(printf '%s' "$path" | sh "$SELF/format.sh" encode) || exit 2
  printf 'result\tmaintainer-test-impact\tpass\t%s\trelease changes an on-box input\t-\n' "$subject" >> "$w/report"
 done < "$w/changed"
 for box in 10.9 golden-gate;do
  awk -v box="$box" -f "$SELF/../lib/maintainer-test-catalog.awk" "$w/catalog" > "$w/suites" ||
   fail 'released maintainer test catalog has malformed or duplicate entries'
  [ -s "$w/suites" ] || fail "released maintainer test catalog has no suites for $box"
  while IFS= read -r suite;do
   git_read ls-tree "$release" -- "$suite" > "$w/suite-entries" || exit 2
   awk -v suite="$suite" '$1~/^100(644|755)$/ && $2=="blob" && $4==suite {found++} END{exit NR!=1 || found!=1}' "$w/suite-entries" ||
    fail "released test is not a regular tracked file: $suite"
   printf 'result\tshipyard-maintainer-host-tests\tblocked\t%s:%s\trelease requires execution on %s\tsh scripts/maintainer-tests.sh --require-passed %s\n' \
    "$box" "$suite" "$box" "$box" >> "$w/report"
  done < "$w/suites"
 done
 status=1
else
 printf 'result\tshipyard-maintainer-host-tests\tnot-applicable\t.\tno installed or maintainer-list release paths changed\t-\n' >> "$w/report"
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
