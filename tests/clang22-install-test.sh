#!/bin/sh
# platform: host-agnostic
# spec: scripts/install-products.sh -- check the installed layout before replacing clang22
set -eu
scripts="$(cd "$(dirname "$0")/../scripts" && pwd)"
STEVEDORE="$(sh "$scripts/fetch_stevedore.sh")"; export STEVEDORE
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/clang-install.XXXXXX")" && pwd)"
trap 'rm -rf "$w"' EXIT
cd "$w"
export SOURCE_DATE_EPOCH=1700000000 COPYFILE_DISABLE=1 INSTALL_PRODUCTS_HOST=linux MAVERGREEN_HOST_ARCH=x86_64 SUDO=
export MAVERGREEN_PRODUCT_NAMES="$w/names" MAVERGREEN_RELEASES="file://$w/releases"
export MAVERGREEN_TAR_CACHE="$w/tars" MAVERGREEN_PKG_CACHE="$w/pkg" MAVERGREEN_INSTALLED="$w/list"
mg="$w/root/usr/local/mavergreen"
triple=x86_64-unknown-linux-gnu
mkdir -p "$mg/clang22/bin"
echo old > "$mg/clang22/bin/clang"
release() {
  name=$1; shift
  grep -q "^$name " names 2>/dev/null || echo "$name dev.mavergreen.$name ${name}repo" >> names
  repo="$w/releases/Mavergreen/${name}repo/releases"
  dest="$repo/download/2"
  mkdir -p "$dest" "opt/mavergreen/$name"
  echo 2 > "$repo/latest"
  sh "$scripts/render-manifest.sh" --stage "$w/stage" --product "$name" --name "$name" --version 2 "$@"
  cp "stage/usr/local/mavergreen/$name/mavergreen.plist" "opt/mavergreen/$name/"
  asset="$name-2-linux-x86_64.tar.gz"
  tar -czf "$dest/$asset" "opt/mavergreen/$name"
  (cd "$dest" && shasum -a 256 "$asset" > SHA256SUMS)
}
install_clang() { sh "$scripts/install-products.sh" --root "$w/root" clang22@2; }
mkdir -p "opt/mavergreen/llvm22/$triple/bin" "opt/mavergreen/llvm22/$triple/lib" \
  "opt/mavergreen/libcxx22/lib/$triple" opt/mavergreen/clang22/bin
for tool in llvm-nm llvm-lipo llvm-strings llvm-otool; do
  echo tool > "opt/mavergreen/llvm22/$triple/bin/$tool"
  chmod +x "opt/mavergreen/llvm22/$triple/bin/$tool"
  ln -s "../../llvm22/$triple/bin/$tool" "opt/mavergreen/clang22/bin/$tool"
done
echo llvm > "opt/mavergreen/llvm22/$triple/lib/libLLVM.so"
for lib in libc++ libc++abi; do echo runtime > "opt/mavergreen/libcxx22/lib/$triple/$lib.so.1"; done
echo new > opt/mavergreen/clang22/bin/clang
release libcxx22
release llvm22 --requires 'libcxx22>=2'
mkdir -p "$mg/sdk10-9/SDKs/MacOSX10.9.sdk"
echo '{}' > "$mg/sdk10-9/SDKs/MacOSX10.9.sdk/SDKSettings.json"
echo 'sdk10-9 dev.mavergreen.sdk10-9 sdks' >> names
sh "$scripts/render-manifest.sh" --stage "$w/root" --product sdk10-9 --name SDK --version 1
release clang22 --requires 'libcxx22>=2' --requires 'llvm22>=2' --requires sdk10-9
install_clang
grep -qx tool "$mg/clang22/bin/llvm-nm"
grep -qx new "$mg/clang22/bin/clang"
mv "$mg/clang22/mavergreen.plist" old.plist
echo old > "$mg/clang22/bin/clang"
mv "$mg/llvm22/$triple/bin/llvm-nm" saved
if install_clang >log 2>&1; then echo 'installed with a missing sibling tool' >&2; exit 1; fi
grep -qx old "$mg/clang22/bin/clang"
mv saved "$mg/llvm22/$triple/bin/llvm-nm"
mv "$mg/libcxx22/lib/$triple/libc++.so.1" saved
if install_clang >log 2>&1; then echo 'installed without the runtime library' >&2; exit 1; fi
grep -qx old "$mg/clang22/bin/clang"
mv saved "$mg/libcxx22/lib/$triple/libc++.so.1"
chmod -x "$mg/llvm22/$triple/bin/llvm-nm"
if install_clang >log 2>&1; then echo 'installed without an executable tool' >&2; exit 1; fi
grep -qx old "$mg/clang22/bin/clang"
chmod +x "$mg/llvm22/$triple/bin/llvm-nm"
install_clang
grep -qx new "$mg/clang22/bin/clang"
test -f "$mg/clang22/SDKs/MacOSX10.9.sdk/SDKSettings.json"
mv "$mg/clang22/mavergreen.plist" retry.plist
echo old > "$mg/clang22/bin/clang"
release clang22 --requires 'libcxx22>=2' --requires 'llvm22>=' --requires sdk10-9
export MAVERGREEN_TAR_CACHE="$w/empty-floor"
if install_clang >log 2>&1; then echo 'accepted empty LLVM floor' >&2; exit 1; fi
grep -q 'symlink escapes product' log || { cat log >&2; exit 1; }
grep -qx old "$mg/clang22/bin/clang"
echo 'clang22-install OK'
