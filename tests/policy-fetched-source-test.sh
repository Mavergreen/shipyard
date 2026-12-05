#!/bin/sh
# platform: host-agnostic
# spec: scripts/verify-fetched-source.sh -- independently measure pinned archive bytes, source ownership and the consumed tree.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-fetched-source.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo;pin=components/alpha/version;method=github-tarball
commit=0123456789abcdef0123456789abcdef01234567
repo=https://github.com/upstream/alpha
mkdir -p "$r/components/alpha" "$w/stage/alpha-$commit"
git -C "$r" init -q
printf 'original source\n' > "$w/stage/alpha-$commit/value.txt"
archive=$w/archive.tar.gz
(cd "$w/stage" && tar czf "$archive" "alpha-$commit") || exit 1
sha=$(shasum -a 256 < "$archive" | cut -c1-64)
printf 'REPO=%s.git\nVERSION=0.1.0\nDIGEST=%s\nTARBALL_SHA256=%s\n' "$repo" "$commit" "$sha" > "$r/$pin"
git -C "$r" add "$pin"
tree=$r/extracted
sh "$here/scripts/fetch_pinned_source.sh" --local-archive "$archive" "$repo" "$commit" "$sha" "$tree"
run() {
 name=$1;expected=$2;verified=$3;ownership=$4;status=0
 sh "$here/scripts/verify-fetched-source.sh" --root "$r" --method "$method" --pin "$pin" --archive "$archive" --tree "$tree" > "$w/$name" || status=$?
 [ "$status" = "$expected" ] && sh "$here/scripts/policy/format.sh" validate "$w/$name" &&
 awk -F '\t' -v verified="$verified" -v ownership="$ownership" '
  $1=="result" && $2=="source-verified" && $3==verified {a++}
  $1=="result" && $2=="source-not-vendored" && $3==ownership {b++}
  END{exit a!=1 || b!=1}
 ' "$w/$name" || { printf 'FAIL: %s expected %s, got %s\n' "$name" "$expected" "$status";cat "$w/$name";exit 1; }
}
run fresh 0 pass pass
printf 'tampered\n' >> "$tree/value.txt"
run tampered 2 fail blocked
printf 'original source\n' > "$tree/value.txt"
cp "$archive" "$w/altered.tar.gz"
printf 'tampered bytes\n' >> "$w/altered.tar.gz"
original_archive=$archive;archive=$w/altered.tar.gz
run wrong-archive 2 fail blocked
archive=$original_archive
git -C "$r" add extracted
run tracked-copy 1 pass fail
rm "$tree/.mavergreen-source"
git -C "$r" add -u
mkdir -p "$r/components/vendor"
vendor_hash=$(sh "$here/scripts/policy/tree-digest.sh" "$tree")
printf 'TREE_SHA256=%s\nTREE_FORMAT=shipyard-tree/v1\n' "$vendor_hash" > "$r/components/vendor/version"
printf '%s\n' '## Conformance deviations' '' '- vendored:extracted: vendor: immutable reviewed upstream' > "$r/INGREDIENTS.md"
git -C "$r" add INGREDIENTS.md components/vendor/version
run declared-vendor 0 pass exempt-with-record
method=release-archive;pin=release.pin;tree=$w/release
url=https://example.invalid/releases/v0.1.0/alpha.tar.gz
printf 'URL=%s\nVERSION=0.1.0\nSHA256=%s\nTOP=alpha-%s\n' "$url" "$sha" "$commit" > "$r/$pin"
git -C "$r" add "$pin"
sh "$here/scripts/fetch_pinned_source.sh" --local-archive "$archive" --release-archive "$url" 0.1.0 "$sha" "alpha-$commit" "$tree"
run release-archive 0 pass pass
printf 'PASS: policy-fetched-source\n'
