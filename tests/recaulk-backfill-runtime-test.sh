#!/bin/sh
# platform: macOS-only -- exercises the pre-system-implementation branches on stock Mavericks
# spec: scripts/policy/explain/backfill-api-behavior.md -- behavior must survive both published library forms.
set -eu
here="$(cd "$(dirname "$0")" && pwd -P)"
case "$(uname -s):$(uname -r)" in
  Darwin:13.*) ;;
  *) echo 'SKIP: Recaulk backfill behavior fixture needs Mavericks'; exit 77 ;;
esac

scripts="$here/../scripts"
w="$(mktemp -d "${TMPDIR:-/tmp}/recaulk-backfill-runtime.XXXXXX")"; trap 'rm -rf "$w"' EXIT
w="$(cd -P "$w" && pwd)"
pin="$(sed -n 's/^RECAULK_VERSION=//p' "$scripts/recaulk.pin")"
[ -n "$pin" ] || exit 1
CL="$(sh "$scripts/fetch_clang22.sh" "$here/../components/clang22")"
SDK="$(sh "$scripts/fetch_sdk.sh")"
sh "$scripts/fetch_product_pkg.sh" recaulk "$pin" "$w/product"
lib="$w/product/lib"
cd "$w"
for linkage in static dylib;do
  case "$linkage" in
    static) input="$lib/librecaulk.a" ;;
    dylib) input="$lib/libRecaulkSystem.dylib" ;;
  esac
  "$CL/bin/clang" --no-default-config -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" \
    -target x86_64-apple-macos10.9 -isysroot "$SDK" -isystem "$w/product/include/recaulk" \
    -std=c11 -Wall -Werror "$here/fixtures/runtime/recaulk-api-contract.c" "$input" -o "$w/$linkage"
  if ! env -i PATH=/usr/bin:/bin DYLD_PRINT_LIBRARIES=1 DYLD_LIBRARY_PATH="$lib" "$w/$linkage" 2>"$w/loads";then
    cat "$w/loads" >&2
    echo "recaulk-backfill-runtime: $linkage behavior failed" >&2
    exit 1
  fi
  case "$linkage" in
    static)
      if grep -Fq libRecaulkSystem.dylib "$w/loads";then
        echo 'recaulk-backfill-runtime: static program loaded shared Recaulk' >&2
        exit 1
      fi ;;
    dylib)
      if ! grep -Fxq "dyld: loaded: $input" "$w/loads";then
        echo 'recaulk-backfill-runtime: shared program did not use the packaged dylib' >&2
        exit 1
      fi ;;
  esac
done
echo 'PASS: packaged Recaulk backfills on Mavericks'
