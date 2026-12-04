#!/bin/sh
# platform: host-agnostic
# spec: scripts/prepare-product-sources.sh -- release archive version and checksum pins are verified from the same tracked snapshot.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/source-split-pins.XXXXXX")
trap 'rm -rf "$w"' EXIT
root=$w/sdl
scripts=$here/scripts
mkdir -p "$root/components/sdl" "$root/components/sdl2-compat"
git -C "$root" init -q
fail() { printf 'FAIL: source split pins: %s\n' "$*" >&2; exit 1; }
hash() { shasum -a 256 < "$1" | cut -c1-64; }

archive() {
 destination=$1; top=$2
 mkdir -p "$w/tree/$top" "${destination%/*}"
 printf '%s verified archive\n' "$top" > "$w/tree/$top/value.txt"
 tar -C "$w/tree" -czf "$destination" "$top"
}
archive "$w/releases/SDL/release-3.4.20/SDL3-3.4.20.tar.gz" SDL3-3.4.20
archive "$w/releases/SDL/release-3.4.21/SDL3-3.4.21.tar.gz" SDL3-3.4.21
archive "$w/releases/sdl2-compat/release-2.32.74/sdl2-compat-2.32.74.tar.gz" sdl2-compat-2.32.74
printf '3.4.20\n' > "$root/UPSTREAM_VERSION"
printf '2.32.74\n' > "$root/components/sdl2-compat/version"
sdl_sha=$(hash "$w/releases/SDL/release-3.4.20/SDL3-3.4.20.tar.gz")
printf '%s\n' "$sdl_sha" > "$root/components/sdl/sha256"
hash "$w/releases/sdl2-compat/release-2.32.74/sdl2-compat-2.32.74.tar.gz" > "$root/components/sdl2-compat/sha256"
printf 'source\tsdl3\trelease-archive-split\tUPSTREAM_VERSION\tcomponents/sdl/sha256\tfile://%s/releases/SDL/release-{version}/SDL3-{version}.tar.gz\tSDL3-{version}\n' "$w" > "$root/sources.tsv"
printf 'source\tsdl2-compat\trelease-archive-split\tcomponents/sdl2-compat/version\tcomponents/sdl2-compat/sha256\tfile://%s/releases/sdl2-compat/release-{version}/sdl2-compat-{version}.tar.gz\tsdl2-compat-{version}\n' "$w" >> "$root/sources.tsv"
git -C "$root" add .

run() {
 want=$1; output=$2; rc=0
 MAVERICKS_SOURCE_CACHE="$w/$output.cache" sh "$scripts/prepare-product-sources.sh" --root "$root" --inputs sources.tsv \
  --out "$w/$output" --manifest "$w/$output.tsv" > "$w/stdout" 2> "$w/stderr" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/stderr" >&2; fail "$output returned $rc, expected $want"; }
 if [ "$want" != 0 ];then
  [ ! -e "$w/$output" ] && [ ! -e "$w/$output.tsv" ] || fail "$output published incomplete evidence"
 fi
}
run 0 both
[ "$(cat "$w/both/sdl3/value.txt")" = 'SDL3-3.4.20 verified archive' ] || fail 'SDL3 archive differs'
[ "$(cat "$w/both/sdl2-compat/value.txt")" = 'sdl2-compat-2.32.74 verified archive' ] || fail 'second archive differs'
cmp -s "$w/both/.shipyard-sources.tsv" "$w/both.tsv" || fail 'manifest publications disagree'
awk -F '\t' -v digest="$sdl_sha" -v hash="$(hash "$root/components/sdl/sha256")" -v version_hash="$(hash "$root/UPSTREAM_VERSION")" '
 $1=="release-pin" && $2=="sdl3" {archive=($3=="components/sdl/sha256" && $4==hash && $5~/\/release-3[.]4[.]20\/SDL3-3[.]4[.]20[.]tar[.]gz$/ && $6=="3.4.20" && $7==digest && $8=="SDL3-3.4.20")}
 $1=="release-version-pin" && $2=="sdl3" {version=($3=="UPSTREAM_VERSION" && $4==version_hash)}
 END {exit !(archive && version)}' "$w/both.tsv" || fail 'manifest lost the two input identities'
grep -Fq "Release pin components/sdl/sha256 for sdl3:" "$w/both/.shipyard-provenance.txt" || fail 'provenance misattributes the checksum'
grep -Fq "Release version pin UPSTREAM_VERSION for sdl3:" "$w/both/.shipyard-provenance.txt" || fail 'provenance omits the version file'
awk -F '\t' '$1=="release-version-pin" && $2=="sdl3" {next} $1=="end" {print "end\t" n;next} NR>1 {n++} {print}' "$w/both.tsv" > "$w/incomplete"
rc=0; sh "$scripts/policy/source-inputs.sh" validate-manifest "$w/incomplete" || rc=$?
[ "$rc" = 2 ] || fail 'accepted manifest after dropping the required version identity'

printf '3.4.21\n' > "$root/UPSTREAM_VERSION"
run 1 mismatched-version-checksum
printf '3.4.20\n' > "$root/UPSTREAM_VERSION"
printf '\n' >> "$root/components/sdl/sha256"
sh "$scripts/policy/snapshot.sh" --root "$root" --out "$w/changed.snapshot"
sh "$scripts/policy/rules/sources.sh" source-inputs-verified --root "$root" --snapshot "$w/changed.snapshot" --prepared "$w/both" > "$w/stale-rule"
awk -F '\t' '$1=="result" && $3=="fail" {stale=1} END {exit !stale}' "$w/stale-rule" || fail 'old preparation accepted after the checksum input bytes changed'
run 0 whitespace-change
cmp -s "$w/both.tsv" "$w/whitespace-change.tsv" && fail 'changed checksum file retained the prior manifest'
git -C "$root" add components/sdl/sha256
git -C "$root" rm --cached -q components/sdl/sha256
run 1 untracked-checksum

# spec: scripts/policy/source-inputs.sh -- Prospero's split pins have a v-prefixed URL, an unprefixed top and trailing blank lines.
root=$w/prospero
mkdir -p "$root/components/prospero"
git -C "$root" init -q
archive "$w/releases/prospero/archive/refs/tags/v0.22.0.tar.gz" prospero-0.22.0
printf '0.22.0\n\n' > "$root/UPSTREAM_VERSION"
printf '%s\n\n' "$(hash "$w/releases/prospero/archive/refs/tags/v0.22.0.tar.gz")" > "$root/components/prospero/sha256"
printf 'source\tprospero\trelease-archive-split\tUPSTREAM_VERSION\tcomponents/prospero/sha256\tfile://%s/releases/prospero/archive/refs/tags/v{version}.tar.gz\tprospero-{version}\n' "$w" > "$root/sources.tsv"
git -C "$root" add .
run 0 prospero-prepared
[ "$(cat "$w/prospero-prepared/prospero/value.txt")" = 'prospero-0.22.0 verified archive' ] || fail 'Prospero archive differs'
sh "$scripts/policy/source-inputs.sh" pin-split "$root/UPSTREAM_VERSION" "$root/components/prospero/sha256" \
 'https://github.com/skeeto/prospero/archive/refs/tags/v{version}.tar.gz' 'prospero-{version}' > "$w/prospero-fields"
IFS="$(printf '\t')" read -r url version top digest < "$w/prospero-fields"
[ "$url" = https://github.com/skeeto/prospero/archive/refs/tags/v0.22.0.tar.gz ] && [ "$version" = 0.22.0 ] && \
 [ "$top" = prospero-0.22.0 ] && [ "$digest" = "$(hash "$w/releases/prospero/archive/refs/tags/v0.22.0.tar.gz")" ] || fail 'literal HTTPS archive recipe resolved incorrectly'
mkdir "$w/bin"
cat > "$w/bin/tar" <<'SH'
#!/bin/sh
set -eu
printf '\n' >> "$PIN_TEST_CHANGE"
exec "$PIN_TEST_TAR" "$@"
SH
chmod +x "$w/bin/tar"
PIN_TEST_CHANGE="$root/UPSTREAM_VERSION" PIN_TEST_TAR="$(command -v tar)" PATH="$w/bin:$PATH" run 2 version-changed-during-preparation
grep -Fq 'source inputs changed during preparation' "$w/stderr" || fail 'preparation did not report changed version bytes'
sed 's|file://[^[:space:]]*|https://{version}.invalid/prospero/v{version}.tar.gz|' "$root/sources.tsv" > "$w/dynamic-declaration"
cp "$w/dynamic-declaration" "$root/sources.tsv"
run 2 dynamic-origin
grep -Fq 'malformed split release pins' "$w/stderr" || fail 'dynamic URL authority did not fail pin validation'
printf 'PASS: policy-source-split-pins\n'
