#!/bin/sh
# platform: host-agnostic
#   usage: mach-readers-test.sh
#          scripts/lib/mach-readers.sh with stub readers and a stub fetch_clang22.sh: no clang22 needed.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../scripts/lib/mach-readers.sh"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/mach-readers.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: mach-readers: $*"; exit 1; }

mkdir -p "$w/apple" "$w/s" "$w/cl/bin"
printf '#!/bin/sh\nexit 0\n' > "$w/apple/ar"; chmod 755 "$w/apple/ar"
printf '#!/bin/sh\necho fetched >> "%s/fetches"\necho "%s/cl"\n' "$w" "$w" > "$w/s/fetch_clang22.sh"
# spec: scripts/lib/mach-readers.sh shipyard_mach_readers_resolve -- an AR that is not an llvm-ar is dropped
#       (Apple's ar refuses the x N the interface runs), so it is fetched with the rest, never kept
( unset OTOOL LIPO; AR="$w/apple/ar" NM=nm SHIPYARD_MG_PREFIX="$w/no-prefix"
  shipyard_mach_readers_resolve
  [ "$SHIPYARD_MACH_UNRESOLVED" = "OTOOL LIPO AR" ] || fail "an Apple AR with a bare nm and no clang22: unresolved '$SHIPYARD_MACH_UNRESOLVED', want 'OTOOL LIPO AR'"
  [ "$NM" = nm ] || fail "the caller's bare nm is kept: NM '$NM'"
  shipyard_mach_readers_fetch "$w/s" "$w/err" || fail "the fetch failed: $(cat "$w/err")"
  [ "$AR" = "$w/cl/bin/llvm-ar" ] || fail "an Apple AR gives way to the fetched llvm-ar: AR '$AR'"
  [ "$OTOOL" = "$w/cl/bin/llvm-otool" ] && [ "$LIPO" = "$w/cl/bin/llvm-lipo" ] || fail "OTOOL '$OTOOL' LIPO '$LIPO' are the fetched clang22's"
  [ "$(grep -c fetched "$w/fetches")" -eq 1 ] || fail "fetch_clang22.sh runs once: $(cat "$w/fetches")"
) || exit 1
echo "ok: an Apple AR with a bare nm and no installed clang22 still fetches the pinned llvm-ar"

printf 'mach-interface: cannot read /p/bin/tool: llvm-nm -gU\n  llvm-nm: error: /p/bin/tool: truncated\n' > "$w/mi.err"
[ "$(shipyard_mach_why "$w/mi.err")" = "llvm-nm: error: /p/bin/tool: truncated" ] \
  || fail "an interface failure's why is the reader's own forwarded line: '$(shipyard_mach_why "$w/mi.err")'"
printf 'fetch_clang22: CLANG22_HOST is '"'"'none'"'"'\n' > "$w/plain.err"
[ "$(shipyard_mach_why "$w/plain.err")" = "fetch_clang22: CLANG22_HOST is 'none'" ] || fail "a bare die line: '$(shipyard_mach_why "$w/plain.err")'"
cat > "$w/fetch.err" <<'ERR'
  curl: (22) The requested URL returned error: 404
fetch_clang22: could not install clang22 22.1.8-mavericks.48 at /usr/local/mavergreen/clang22 (install-products: no release), so clang22 22.1.8-mavericks.48 goes to /c/linux, without path parity with /usr/local/mavergreen/clang22
  fetch_product_pkg: SHA256SUMS lists no clang22-22.1.8-mavericks.48-linux-x86_64.tar.gz
fetch_clang22: could not fetch and verify clang22-22.1.8-mavericks.48-linux-x86_64.tar.gz
ERR
[ "$(shipyard_mach_why "$w/fetch.err")" = "fetch_clang22: could not fetch and verify clang22-22.1.8-mavericks.48-linux-x86_64.tar.gz" ] \
  || fail "a failed fetch's why is fetch_clang22's die line, not a forwarded one: '$(shipyard_mach_why "$w/fetch.err")'"
echo "ok: the why line is the reader's own complaint, or fetch_clang22's die line for a failed fetch"
echo "PASS: mach-readers"
