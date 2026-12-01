#!/bin/sh
# platform: host-agnostic
# spec: scripts/fetch_7zz.sh header -- offline release fixtures exercise pinned verification, reuse and refusal.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/fetch-7zz-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
mkdir -p "$T/scripts" "$T/bin" "$T/release/26.06" "$T/source"
cp "$ROOT/scripts/fetch_7zz.sh" "$ROOT/scripts/mavericks_fetch.sh" "$T/scripts/"
printf '#!/bin/sh\ncase "$1" in -s) echo Linux ;; -m) echo x86_64 ;; esac\n' > "$T/bin/uname"
chmod +x "$T/bin/uname"
printf '#!/bin/sh\necho "7-Zip (z) 26.06 (x64) : fixture"\n' > "$T/source/7zz"
chmod +x "$T/source/7zz"
tar -cJf "$T/release/26.06/7z2606-linux-x64.tar.xz" -C "$T/source" 7zz
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -c1-64; }
printf 'SEVENZIP_VERSION=26.06\nSEVENZIP_SHA256=%s\n' "$(sha "$T/release/26.06/7z2606-linux-x64.tar.xz")" > "$T/scripts/7zz.pin"
PATH="$T/bin:$PATH"; export PATH
SEVENZIP_CACHE="$T/cache with spaces" SEVENZIP_RELEASES="file://$T/release"; export SEVENZIP_CACHE SEVENZIP_RELEASES
fetch() { sh "$T/scripts/fetch_7zz.sh" "$@"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
first=$(fetch) || fail 'valid pinned archive must fetch'
[ "$first" = "$SEVENZIP_CACHE/26.06/7zz" ] && [ -x "$first" ] || fail 'stdout must be one absolute executable path'
rm -rf "$T/release"
[ "$(fetch)" = "$first" ] || fail 'verified archive must work offline'
printf '#!/bin/sh\necho "7-Zip (z) 26.06 fake"\n' > "$first"
fetch >/dev/null || fail 'cache tampering must be repaired from verified archive'
cmp "$first" "$T/source/7zz" || fail 'must not trust version-only cached executable'
rm "$first"
mkdir "$T/do not overwrite"
printf keep > "$T/do not overwrite/keep"
ln -s "$T/do not overwrite" "$first"
if fetch >"$T/out" 2>"$T/err"; then fail 'cached executable symlink to directory must refuse'; fi
[ "$(cat "$T/do not overwrite/keep")" = keep ] && [ ! -e "$T/do not overwrite/7zz" ] || fail 'symlink cache destination was written through'
rm "$first"
mkdir "$first"
if fetch >"$T/out" 2>"$T/err"; then fail 'directory at cached executable must refuse'; fi
[ ! -e "$first/7zz" ] || fail 'directory cache destination was written into'
rmdir "$first"
printf corrupt > "$SEVENZIP_CACHE/26.06/7z2606-linux-x64.tar.xz"
if fetch >"$T/out" 2>"$T/err"; then fail 'bad archive digest must refuse'; fi
[ ! -s "$T/out" ] || fail 'failed fetch printed executable'
mkdir -p "$T/release/26.06"
printf '#!/bin/sh\necho "7-Zip (z) 25.01 (x64) : stale"\n' > "$T/source/7zz"
tar -cJf "$T/release/26.06/7z2606-linux-x64.tar.xz" -C "$T/source" 7zz
printf 'SEVENZIP_VERSION=26.06\nSEVENZIP_SHA256=%s\n' "$(sha "$T/release/26.06/7z2606-linux-x64.tar.xz")" > "$T/scripts/7zz.pin"
if fetch >"$T/out" 2>"$T/err"; then fail 'verified archive with wrong reader version must refuse'; fi
grep -q 'does not report version 26.06' "$T/err" || fail 'wrong version diagnostic'
printf 'SEVENZIP_VERSION=latest\nSEVENZIP_SHA256=bad\n' > "$T/scripts/7zz.pin"
if fetch >"$T/out" 2>"$T/err"; then fail 'malformed pin must refuse'; fi
if fetch unexpected >"$T/out" 2>"$T/err"; then fail 'arguments must refuse'; fi
printf 'SEVENZIP_VERSION=26.06\nSEVENZIP_SHA256=%s\n' "$(printf '%064d' 0)" > "$T/scripts/7zz.pin"
printf '#!/bin/sh\necho Darwin\n' > "$T/bin/uname"
if fetch >"$T/out" 2>"$T/err"; then fail 'unsupported host must refuse'; fi
grep -q 'only Linux x86_64' "$T/err" || fail 'unsupported host diagnostic'
printf 'PASS: fetch-7zz verified fetch, offline reuse, tamper repair and refusal\n'
