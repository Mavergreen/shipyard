#!/bin/sh
# platform: host-agnostic
# spec: scripts/prepare-product-sources.sh -- complete preparation binds every pin and patch before publication.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/source_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/prepare-sources.XXXXXX")"; trap 'rm -rf "$w"' EXIT
source_fixture "$w"
S="$here/scripts/prepare-product-sources.sh"
fail() { echo "FAIL: prepare-product-sources: $*" >&2; exit 1; }
run() { want=$1; shift; rc=0; sh "$S" --root "$w/repo" --inputs inputs.tsv --out "$w/$1" --manifest "$w/$1.tsv" > "$w/out" 2> "$w/err" || rc=$?; [ "$rc" = "$want" ] || fail "exit $rc, want $want: $(cat "$w/err")"; }
cp "$w/repo/inputs.tsv" "$w/all-inputs"
awk '!/patch-set.*beta/' "$w/all-inputs" > "$w/repo/inputs.tsv"
run 1 missing-patch
[ ! -e "$w/missing-patch" ] && [ ! -e "$w/missing-patch.tsv" ] || fail 'incomplete coverage published outputs'
awk '!/source.*beta/' "$w/all-inputs" > "$w/repo/inputs.tsv"
run 1 missing-source
cp "$w/all-inputs" "$w/repo/inputs.tsv"
printf '\000' >> "$w/repo/inputs.tsv"
run 2 nul-input
cp "$w/all-inputs" "$w/repo/inputs.tsv"
cp "$w/repo/pins/beta.pin" "$w/pin-before-nul"; printf '\000' >> "$w/repo/pins/beta.pin"
run 2 nul-pin
cp "$w/pin-before-nul" "$w/repo/pins/beta.pin"
run 0 first
[ "$(cat "$w/first/alpha/value.txt")" = 'alpha patched' ] && [ "$(cat "$w/first/beta/value.txt")" = 'beta patched' ] || fail 'both upstreams must be patched'
[ -f "$w/first/.shipyard-sources.tsv" ] || fail 'published tree lacks its authoritative manifest'
cmp -s "$w/first/.shipyard-sources.tsv" "$w/first.tsv" || fail 'manifest publications disagree'
run 0 repeat
cmp -s "$w/first.tsv" "$w/repeat.tsv" || fail 'unchanged inputs changed provenance'
run 2 first
cp "$w/repo/pins/beta.pin" "$w/original-pin"
printf '\n' >> "$w/repo/pins/beta.pin"
run 0 changed-pin
cmp -s "$w/first.tsv" "$w/changed-pin.tsv" && fail 'changed pin bytes retained the old manifest'
cp "$w/original-pin" "$w/repo/pins/beta.pin"
mv "$w/repo/patches-alpha/001.patch" "$w/repo/patches-alpha/003.patch"
sed 's|patches-alpha/001.patch|patches-alpha/003.patch|' "$w/repo/compatibility-decisions.tsv" > "$w/reordered-decisions"
cp "$w/repo/compatibility-decisions.tsv" "$w/original-decisions"; cp "$w/reordered-decisions" "$w/repo/compatibility-decisions.tsv"
git -C "$w/repo" add -A
run 0 changed-order
awk -F '\t' '$1=="patch" && $3=="patches-alpha/003.patch" && $5==2 {found=1} END {exit !found}' "$w/changed-order.tsv" || fail 'patch ordering was not derived from actual applied names'
cp "$w/original-decisions" "$w/repo/compatibility-decisions.tsv"; mv "$w/repo/patches-alpha/003.patch" "$w/repo/patches-alpha/001.patch"
git -C "$w/repo" add -A
sed 's/^SHA256=.*/SHA256=0000000000000000000000000000000000000000000000000000000000000000/' "$w/original-pin" > "$w/repo/pins/beta.pin"
run 1 failed-fetch
[ ! -e "$w/failed-fetch" ] && [ ! -e "$w/failed-fetch.tsv" ] || fail 'failed fetch published incomplete source inputs'
cp "$w/original-pin" "$w/repo/pins/beta.pin"
printf 'changed\n' >> "$w/repo/pins/beta.pin"
run 2 malformed-pin
[ ! -e "$w/malformed-pin" ] && [ ! -e "$w/malformed-pin.tsv" ] || fail 'malformed data published output'
sed '$d' "$w/repo/pins/beta.pin" > "$w/pin"; cp "$w/pin" "$w/repo/pins/beta.pin"
mkdir "$w/git-origin"; git -C "$w/git-origin" init -q
printf 'git source bytes\n' > "$w/git-origin/file"
git -C "$w/git-origin" add file
git -C "$w/git-origin" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm initial
commit="$(git -C "$w/git-origin" rev-parse HEAD)"; ref="$(git -C "$w/git-origin" symbolic-ref --short HEAD)"
printf 'REPO=file://%s/git-origin\nREF=%s\nDIGEST=%s\n' "$w" "$ref" "$commit" > "$w/repo/pins/git-extra.pin"
printf 'source\tgit-extra\tgit\tpins/git-extra.pin\n' >> "$w/repo/inputs.tsv"
run 0 git-source
[ "$(cat "$w/git-source/git-extra/file")" = 'git source bytes' ] && [ ! -e "$w/git-source/git-extra/.git" ] || fail 'Git source export was incomplete'
git -C "$w/git-origin" update-index --add --cacheinfo 160000,0123456789abcdef0123456789abcdef01234567,submodule
git -C "$w/git-origin" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm gitlink
commit="$(git -C "$w/git-origin" rev-parse HEAD)"
printf 'REPO=file://%s/git-origin\nREF=%s\nDIGEST=%s\n' "$w" "$ref" "$commit" > "$w/repo/pins/git-extra.pin"
run 2 submodule
[ ! -e "$w/submodule" ] && [ ! -e "$w/submodule.tsv" ] || fail 'unaccounted Git submodule published output'
awk '!/^patches-beta/' "$w/repo/compatibility-decisions.tsv" > "$w/decisions"; cp "$w/decisions" "$w/repo/compatibility-decisions.tsv"
run 1 unclassified-compat
[ ! -e "$w/unclassified-compat" ] || fail 'unclassified adaptation published output'
printf 'PASS: prepare-product-sources\n'
