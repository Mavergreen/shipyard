#!/bin/sh
# platform: host-agnostic
# spec: scripts/prepare-product-sources.sh -- SHA-pinned release archives retain their actual version/URL provenance without invented Git commit identities.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/source_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/source-release-archive.XXXXXX")
trap 'rm -rf "$w"' EXIT
source_fixture "$w"
mkdir "$w/releases"
for name in alpha beta;do
 mkdir "$w/releases/$name-1.2.0"
 printf '%s original\n' "$name" > "$w/releases/$name-1.2.0/value.txt"
 printf 'other original\n' > "$w/releases/$name-1.2.0/other.txt"
 (cd "$w/releases" && tar czf "$name-1.2.0.tar.gz" "$name-1.2.0") || exit 1
 sha=$(shasum -a 256 < "$w/releases/$name-1.2.0.tar.gz" | cut -c1-64)
 printf 'URL=file://%s/releases/%s-1.2.0.tar.gz\nVERSION=1.2.0\nSHA256=%s\nTOP=%s-1.2.0\n' "$w" "$name" "$sha" "$name" > "$w/repo/pins/$name.pin"
done
sed 's/github-tarball/release-archive/g' "$w/repo/inputs.tsv" > "$w/release-inputs"
cp "$w/release-inputs" "$w/repo/inputs.tsv"
git -C "$w/repo" add .
run() {
 want=$1;name=$2;rc=0
 sh "$here/scripts/prepare-product-sources.sh" --root "$w/repo" --inputs inputs.tsv --out "$w/$name" --manifest "$w/$name.tsv" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: release archive $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" != 0 ];then [ ! -e "$w/$name" ] && [ ! -e "$w/$name.tsv" ] || { echo 'FAIL: failed release preparation published output';exit 1; };fi
}
run 0 prepared
[ "$(cat "$w/prepared/alpha/value.txt")" = 'alpha patched' ] && [ "$(cat "$w/prepared/beta/value.txt")" = 'beta patched' ] || { echo 'FAIL: release source patches were not applied';exit 1; }
sh "$here/scripts/policy/source-inputs.sh" validate-manifest "$w/prepared.tsv"
awk -F '\t' '$1=="source" {n++;if($4!="release-archive")bad=1} $1=="release-pin" {pins++;if($6!="1.2.0" || $8!=$2 "-1.2.0")bad=1} $1=="pin" {bad=1} END{exit bad || n!=2 || pins!=2}' "$w/prepared.tsv" || { echo 'FAIL: archive manifest invented a commit or lost a release';exit 1; }
# spec: scripts/prepare-product-sources.sh -- A release source cannot acquire a forged Git commit through an alternate pin row.
awk -F '\t' 'BEGIN{OFS="\t"} $1=="release-pin" {$1="pin";$6="0123456789abcdef0123456789abcdef01234567";$8="-"} {print}' "$w/prepared.tsv" > "$w/forged-commit.tsv"
rc=0
sh "$here/scripts/policy/source-inputs.sh" validate-manifest "$w/forged-commit.tsv" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: release manifest accepted a fabricated commit pin';exit 1; }
grep -q 'release 1.2.0' "$w/prepared/.shipyard-provenance.txt" || { echo 'FAIL: provenance lost release version';exit 1; }
if grep -q 'commit ' "$w/prepared/.shipyard-provenance.txt";then echo 'FAIL: release provenance claims a Git commit';exit 1;fi
sh "$here/scripts/policy-check.sh" --root "$w/repo" --sources "$w/prepared" --format records > "$w/check"
cp "$w/repo/pins/beta.pin" "$w/original-pin"
sed 's/^SHA256=.*/SHA256=0000000000000000000000000000000000000000000000000000000000000000/' "$w/original-pin" > "$w/repo/pins/beta.pin"
run 1 checksum-failure
sed 's/^TOP=.*/TOP=wrong-top/' "$w/original-pin" > "$w/repo/pins/beta.pin"
run 1 wrong-top
cp "$w/original-pin" "$w/repo/pins/beta.pin"
printf 'DIGEST=0123456789abcdef0123456789abcdef01234567\n' >> "$w/repo/pins/beta.pin"
run 2 ambiguous-commit
cp "$w/original-pin" "$w/repo/pins/beta.pin"
sed 's|^URL=.*|URL=http://example.invalid/source.tar.gz|' "$w/original-pin" > "$w/repo/pins/beta.pin"
run 2 insecure-origin
sed 's|^TOP=.*|TOP=../outside|' "$w/original-pin" > "$w/repo/pins/beta.pin"
run 2 escaped-root
cp "$w/original-pin" "$w/repo/pins/beta.pin"
sha=$(sed -n 's/^SHA256=//p' "$w/original-pin")
url=file://$w/releases/beta-1.2.0.tar.gz
sh "$here/scripts/fetch_pinned_source.sh" --release-archive "$url" 1.2.0 "$sha" beta-1.2.0 "$w/direct" > "$w/out" 2> "$w/error"
grep -q '^release-archive .* 1.2.0 ' "$w/direct/.mavergreen-source" || { echo 'FAIL: source marker invented a commit';exit 1; }
printf 'keep existing destination\n' > "$w/direct/keep"
rc=0
sh "$here/scripts/fetch_pinned_source.sh" --release-archive "$url" 1.2.0 "$sha" wrong-top "$w/direct" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ "$(cat "$w/direct/keep")" = 'keep existing destination' ] || { echo 'FAIL: failed archive replacement changed existing destination';exit 1; }
# spec: scripts/prepare-product-sources.sh -- A tar which writes a member through an earlier symlink must not modify its target.
mkdir -p "$w/attack-a/top" "$w/attack-b/top/alias" "$w/outside"
printf 'original\n' > "$w/outside/target"
ln -s "$w/outside" "$w/attack-a/top/alias"
printf 'changed\n' > "$w/attack-b/top/alias/target"
tar cf "$w/attack.tar" -C "$w/attack-a" top
tar rf "$w/attack.tar" -C "$w/attack-b" top/alias/target
gzip -c "$w/attack.tar" > "$w/attack.tar.gz"
attack_sha=$(shasum -a 256 < "$w/attack.tar.gz" | cut -c1-64)
rc=0
sh "$here/scripts/fetch_pinned_source.sh" --release-archive "file://$w/attack.tar.gz" 1.2 "$attack_sha" top "$w/attack-result" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/attack-result" ] && [ "$(cat "$w/outside/target")" = original ] || { echo 'FAIL: archive extraction escaped through symlink';exit 1; }
mkdir "$w/root-link"
ln -s "$w/outside" "$w/root-link/top"
tar czf "$w/root-link.tar.gz" -C "$w/root-link" top
root_sha=$(shasum -a 256 < "$w/root-link.tar.gz" | cut -c1-64)
rc=0
sh "$here/scripts/fetch_pinned_source.sh" --release-archive "file://$w/root-link.tar.gz" 1.2 "$root_sha" top "$w/root-result" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/root-result" ] && [ ! -L "$w/root-result" ] && [ ! -e "$w/outside/.mavergreen-source" ] || { echo "FAIL: archive root symlink accepted ($rc) or wrote through it";exit 1; }
printf 'PASS: policy-source-release-archive\n'
