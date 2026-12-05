#!/bin/sh
# platform: host-agnostic
# spec: scripts/shipyard-scaffold.sh -- generated workflows use the reviewed major for each official GitHub action.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/action-version-current.XXXXXX")
trap 'rm -rf "$w"' EXIT
cp -pR "$here/scripts" "$w/scripts"
cat > "$w/facts" <<'FACTS'
schema	shipyard-scaffold-facts/v1
identity	product	Widget
identity	versioning	port
identity	upstream-version	1.2.3
identity	release-model	auto-cut
identity	build-host	linux
end	5
FACTS
template=$w/scripts/templates/scaffold-build.yml.in
cp -p "$template" "$w/template"
scaffold() {
 sh "$w/scripts/shipyard-scaffold.sh" outside-upstream widget --out "$w/$1" --facts "$w/facts"
}
scaffold original > "$w/report"
grep -q 'uses: actions/checkout@v7' "$w/original/.github/workflows/ci.yml"
sed 's|actions/checkout@v7|actions/checkout@v6|' "$w/template" > "$template"
rc=0;scaffold stale > "$w/stale.report" 2> "$w/error" || rc=$?
[ "$rc" != 0 ] && [ ! -e "$w/stale" ] && grep -Fq 'actions/checkout' "$w/error" ||
 { printf 'FAIL: stale action reference published a new scaffold\n';cat "$w/error";exit 1; }
sed 's|actions/checkout@v7|actions/cache@v6|' "$w/template" > "$template"
scaffold reviewed-other-major > "$w/report"
sed 's|actions/checkout@v7|actions/checkout@V7|' "$w/template" > "$template"
rc=0;scaffold wrong-case > "$w/wrong-case.report" 2> "$w/error" || rc=$?
[ "$rc" != 0 ] && [ ! -e "$w/wrong-case" ] && grep -Fq 'actions/checkout@V7' "$w/error"
sed 's|actions/checkout@v7|actions/unknown-official@v7|' "$w/template" > "$template"
rc=0;scaffold uncatalogued > "$w/uncatalogued.report" 2> "$w/error" || rc=$?
[ "$rc" != 0 ] && [ ! -e "$w/uncatalogued" ] && grep -Fq 'unknown-official' "$w/error"
printf 'PASS: policy-action-version-current\n'
