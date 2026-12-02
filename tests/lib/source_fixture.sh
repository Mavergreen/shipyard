# platform: host-agnostic
# spec: tests/prepare-product-sources-test.sh -- two independent verified upstreams and patch sets.
source_fixture() {
  mkdir -p "$1/repo/pins" "$1/repo/patches-alpha" "$1/repo/patches-beta"
  git -C "$1/repo" init -q
  printf '.superpowers/\n.idea/\n' > "$1/repo/.gitignore"
  printf 'inputs\n' > "$1/repo/INGREDIENTS.md"
  printf 'reviewed compatibility change\n' > "$1/repo/evidence.txt"
  : > "$1/repo/inputs.tsv"; : > "$1/repo/compatibility-decisions.tsv"
  for name in alpha beta; do
    commit=0123456789abcdef0123456789abcdef01234567
    mkdir -p "$1/archive/$name-$commit" "$1/codeload/acme/$name/tar.gz"
    printf '%s original\n' "$name" > "$1/archive/$name-$commit/value.txt"
    printf 'other original\n' > "$1/archive/$name-$commit/other.txt"
    (cd "$1/archive" && tar czf "$1/codeload/acme/$name/tar.gz/$commit" "$name-$commit") || return 1
    digest="$(shasum -a 256 < "$1/codeload/acme/$name/tar.gz/$commit" | cut -c1-64)"
    printf 'REPO=https://github.com/acme/%s\nDIGEST=%s\nSHA256=%s\n' "$name" "$commit" "$digest" > "$1/repo/pins/$name.pin"
    printf 'source\t%s\tgithub-tarball\tpins/%s.pin\n' "$name" "$name" >> "$1/repo/inputs.tsv"
    printf 'patch-set\t%s\tpatches-%s\n' "$name" "$name" >> "$1/repo/inputs.tsv"
    printf '%s\n' '--- a/value.txt' '+++ b/value.txt' '@@ -1 +1 @@' "-$name original" "+$name patched" > "$1/repo/patches-$name/001.patch"
    hash="$(shasum -a 256 < "$1/repo/patches-$name/001.patch" | cut -c1-64)"
    printf 'patches-%s/001.patch\t%s\tshared\trequired adaptation\tevidence.txt\tupstream accepts change\t-\t-\n' "$name" "$hash" >> "$1/repo/compatibility-decisions.tsv"
  done
  printf '%s\n' '--- a/other.txt' '+++ b/other.txt' '@@ -1 +1 @@' '-other original' '+other patched' > "$1/repo/patches-alpha/002.patch"
  hash="$(shasum -a 256 < "$1/repo/patches-alpha/002.patch" | cut -c1-64)"
  printf 'patches-alpha/002.patch\t%s\tshared\trequired adaptation\tevidence.txt\tupstream accepts change\t-\t-\n' "$hash" >> "$1/repo/compatibility-decisions.tsv"
  git -C "$1/repo" add .
  MAVERICKS_CODELOAD="file://$1/codeload"; MAVERICKS_SOURCE_CACHE="$1/cache"; SHIPYARD_FETCH_BACKOFF=0
  export MAVERICKS_CODELOAD MAVERICKS_SOURCE_CACHE SHIPYARD_FETCH_BACKOFF
}
