#!/bin/sh
# platform: host-agnostic
#   usage: fetch-product-tar-thin-test.sh
#          fetch_product_tar.sh --thin against a file:// macos-universal fixture built with the pinned
#          clang22 (its arm64 slice an x86_64 object relabelled, as 10.9's clang22 builds no arm64): a fat file is left with ARCH alone, single-arch files are untouched, a fat file
#          lacking ARCH fails naming it and leaves DEST as it was, and the stamp trusts a repeat call
#          with the same --thin without fetching while a call with another --thin, or none, re-unpacks.
#          Without clang22: SKIP, exit 77.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
H="$here/../scripts/fetch_product_tar.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(cd -P "$(mktemp -d "${_tmp%/}/fetch-product-tar-thin.XXXXXX")" && pwd)"; trap 'chmod -R u+w "$w" 2>/dev/null; rm -rf "$w"' EXIT
fail() { echo "FAIL: fetch_product_tar --thin: $*"; exit 1; }
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22" 2>/dev/null)" || { echo "SKIP: no clang22"; exit 77; }
LIPO="$CL/bin/llvm-lipo"; export LIPO
obj() { "$CL/bin/clang" --no-default-config -c -target "$1" -x c - -o "$2" < "$w/f.c" || fail "clang22 could not build $2"; }
printf 'int f(void) { return 0; }\n' > "$w/f.c"
obj x86_64-apple-macos10.9 "$w/x86_64.o"
cp "$w/x86_64.o" "$w/arm64.o"
printf '\014\000\000\001\000\000\000\000' | dd of="$w/arm64.o" bs=1 seek=4 conv=notrunc 2>/dev/null || fail "could not relabel arm64.o"
obj i386-apple-macos10.9 "$w/i386.o"
rel="$w/rel/Mavergreen/widget-repo/releases/download/v1.0"
mkdir -p "$rel"
printf 'widget dev.mavergreen.widget widget-repo\n' > "$w/names"
build() {  # $1 = the slices of lib/fat.o, joined by +
  rm -rf "$w/src"; mkdir -p "$w/src/widget-1.0/bin" "$w/src/widget-1.0/lib"
  printf '#!/bin/sh\necho ok\n' > "$w/src/widget-1.0/bin/tool"; chmod 755 "$w/src/widget-1.0/bin/tool"
  cp "$w/x86_64.o" "$w/src/widget-1.0/lib/thin.o"
  "$LIPO" -create "$w/x86_64.o" "$w/arm64.o" -output "$w/src/widget-1.0/lib/universal.o" || fail "llvm-lipo -create"
  _sl="$1"; set --; IFS=+; for a in $_sl; do set -- "$@" "$w/$a.o"; done; unset IFS
  "$LIPO" -create "$@" -output "$w/src/widget-1.0/lib/fat.o" || fail "llvm-lipo -create $_sl"
  "$LIPO" -create "$w/arm64.o" -output "$w/src/widget-1.0/lib/one.o" || fail "llvm-lipo -create one slice"
  cp "$w/src/widget-1.0/lib/one.o" "$w/one.o"
  (cd "$w/src" && COPYFILE_DISABLE=1 tar -czf "$rel/widget-1.0-macos-universal.tar.gz" widget-1.0) || fail "tar"
  if command -v sha256sum >/dev/null 2>&1; then s="$(sha256sum "$rel/widget-1.0-macos-universal.tar.gz")"
  else s="$(shasum -a 256 "$rel/widget-1.0-macos-universal.tar.gz")"; fi
  printf '%s  widget-1.0-macos-universal.tar.gz\n' "${s%% *}" > "$rel/SHA256SUMS"
  rm -rf "$w/cache"
}
fetch() {  # fetch_product_tar.sh's options; output in $w/out
  rc=0
  MAVERGREEN_PRODUCT_NAMES="$w/names" MAVERGREEN_RELEASES="file://$w/rel" MAVERGREEN_TAR_CACHE="$w/cache" \
    sh "$H" --platform macos-universal "$@" widget 1.0 "$w/dest" > "$w/out" 2>&1 || rc=$?
}
archs() { "$LIPO" -info "$w/dest/$1" | sed -n 's/.*: //p' | xargs; }
cached="$w/cache/widget-repo/v1.0/widget-1.0-macos-universal.tar.gz"

build x86_64+arm64
fetch --thin x86_64
[ "$rc" -eq 0 ] || fail "--thin x86_64: exit $rc: $(cat "$w/out")"
[ "$(archs lib/fat.o)" = x86_64 ] || fail "lib/fat.o should hold x86_64 alone, not $(archs lib/fat.o)"
[ "$(archs lib/universal.o)" = x86_64 ] || fail "lib/universal.o should hold x86_64 alone, not $(archs lib/universal.o)"
"$LIPO" -info "$w/dest/lib/fat.o" | grep -q '^Non-fat file' || fail "lib/fat.o should be thin: $("$LIPO" -info "$w/dest/lib/fat.o")"
cmp -s "$w/dest/lib/thin.o" "$w/x86_64.o" || fail "a single-arch Mach-O file must be left alone"
cmp -s "$w/dest/lib/one.o" "$w/one.o" || fail "a fat file of one arch must be left alone"
[ "$(cat "$w/dest/bin/tool")" = '#!/bin/sh
echo ok' ] && [ -x "$w/dest/bin/tool" ] || fail "a script must be left alone, executable"
grep -q " tag=v1.0 thin=x86_64\$" "$w/dest/.mavergreen-archive-sha256" || fail "the stamp should name the tag and the thin arch: $(cat "$w/dest/.mavergreen-archive-sha256")"
echo "ok: --thin x86_64 leaves fat files x86_64 alone and single-arch files untouched"

rm -f "$cached"
fetch --thin x86_64
[ "$rc" -eq 0 ] || fail "a repeat --thin x86_64: exit $rc: $(cat "$w/out")"
[ ! -e "$cached" ] || fail "a repeat call with the same --thin must trust the tree, not fetch the archive"
rm -f "$w/dest/.mavergreen-tree-verified"; echo kept > "$w/dest/marker"
fetch --thin x86_64
[ "$rc" -eq 0 ] || fail "a repeat --thin x86_64 with no trust stamp: exit $rc: $(cat "$w/out")"
[ "$(cat "$w/dest/marker")" = kept ] && [ "$(archs lib/fat.o)" = x86_64 ] || fail "a thinned tree whose stamp names the same --thin is kept once it compares equal"
rm -f "$w/dest/marker"
echo "ok: the stamp trusts a repeat call with the same --thin, and a thinned tree that lost its trust stamp compares equal"

fetch --thin arm64
[ "$rc" -eq 0 ] || fail "--thin arm64 after x86_64: exit $rc: $(cat "$w/out")"
[ -e "$cached" ] || fail "a call with another --thin must not trust the tree"
[ "$(archs lib/fat.o)" = arm64 ] || fail "--thin arm64 after x86_64 should leave arm64 alone, not $(archs lib/fat.o)"
[ "$(archs lib/thin.o)" = x86_64 ] || fail "a single-arch x86_64 file stays under --thin arm64"
rm -f "$cached"
fetch
[ "$rc" -eq 0 ] || fail "no --thin after a thinned call: exit $rc: $(cat "$w/out")"
[ -e "$cached" ] || fail "a call with no --thin must not trust a thinned tree"
[ "$(archs lib/fat.o)" = "x86_64 arm64" ] || fail "no --thin should leave lib/fat.o fat, not $(archs lib/fat.o)"
fetch --thin x86_64
[ "$rc" -eq 0 ] && [ "$(archs lib/fat.o)" = x86_64 ] || fail "--thin x86_64 after an unthinned call: exit $rc: $(cat "$w/out")"
echo "ok: a call with another --thin, or none, does not trust a thinned tree"

build i386+x86_64
rm -rf "$w/dest"; mkdir "$w/dest"; echo kept > "$w/dest/marker"
fetch --thin arm64
[ "$rc" -eq 1 ] || fail "--thin arm64 on a fat file without arm64: exit $rc, want 1: $(cat "$w/out")"
grep -q 'lib/fat.o has no arm64 slice' "$w/out" || fail "the failure should name lib/fat.o: $(cat "$w/out")"
[ "$(cat "$w/dest/marker")" = kept ] && [ ! -e "$w/dest/lib" ] || fail "a failed --thin must leave DEST as it was"
echo "ok: --thin on a fat file lacking that arch fails naming it"
echo PASS
