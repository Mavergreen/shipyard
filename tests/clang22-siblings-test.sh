#!/bin/sh
# platform: host-agnostic
# spec: README.md "Split clang22" -- exercise real file releases, including Mac package payloads
set -eu
s="$(cd "$(dirname "$0")/../scripts" && pwd)"
STEVEDORE="$(sh "$s/fetch_stevedore.sh")"; export STEVEDORE
w="$(mktemp -d "${TMPDIR:-/tmp}/clang-siblings.XXXXXX")"
trap 'rm -rf "$w"' EXIT
cd "$w"
export HOME="$w/home" MAVERGREEN_RELEASES="file://$w/releases" CLANG22_INSTALLED="$w/installed"
export MAVERGREEN_CLANG22_CACHE=cache MAVERGREEN_PKG_CACHE="$w/pkg" MAVERGREEN_TAR_CACHE="$w/tar"
export SOURCE_DATE_EPOCH=1700000000 SHIPYARD_FETCH_TRIES=1
v=22.1.8-mavericks.53
l=22.1.8-mavericks.5
c=22.1.8-mavericks.52
triple=x86_64-unknown-linux-gnu
mkdir -p pin installed "$HOME" cache/"$v"/linux
echo unrelated > installed/keep
echo legacy > cache/"$v"/linux/keep
echo "$v" > pin/version
pins() { printf '%s %s %s\n' "$v" "$l" "$1" > pin/siblings; }
pins "$c"
mkdir -p sdk/MacOSX10.9.sdk/usr/lib sdk/MacOSX10.9.sdk/usr/include
touch sdk/MacOSX10.9.sdk/usr/lib/libSystem.tbd
tar -czf sdk.tar -C sdk MacOSX10.9.sdk
MAVERICKS_SDK_SHA256="$(shasum -a 256 sdk.tar | awk '{print $1}')"
export MAVERICKS_SDK_SHA256 MAVERICKS_SDK_URL="file://$w/sdk.tar" MAVERICKS_SDK_CACHE="$w/sdkcache"
fetch() { CLANG22_HOST="$1" sh "$s/fetch_clang22.sh" pin; }
fail() { echo "FAIL: $*" >&2; exit 1; }
reject() {
  if fetch "$1" >out 2>err; then fail "accepted $2"; fi
  grep -q "$2" err || { cat err >&2; fail "expected $2"; }
}
asset() {
  product=$1; version=$2; shift 2
  repo="$(sh "$s/product-name.sh" repo "$product")"
  dest="$w/releases/Mavergreen/$repo/releases/download/$version"
  mkdir -p "$dest"
  root="$w/$host-$product-$version"
  prefix="$root/usr/local/mavergreen/$product"
  mkdir -p "$prefix"
  cp -R "src/$product/." "$prefix/"
  sh "$s/render-manifest.sh" --stage "$root" --product "$product" --name "$product" --version "$version" "$@" >/dev/null
  if [ "$host" = linux ]; then
    mkdir "$root/opt"
    mv "$root/usr/local/mavergreen" "$root/opt/"
    file="$product-$version-linux-x86_64.tar.gz"
    tar -czf "$dest/$file" -C "$root" opt
  else
    id="$(sh "$s/product-name.sh" identifier "$product")"
    file="$product-$version.pkg"
    case "$product" in
      clang22) file="mavericks-clang-22-native-$version.pkg" ;;
      clang22-cross) file="mavericks-clang-22-cross-$version.pkg" ;;
    esac
    sh "$s/build_component_pkg.sh" --root "$root" --identifier "$id" --version 1.0 --install-location / --out "$root.pkg" >/dev/null
    cat > dist.xml <<XML
<installer-gui-script minSpecVersion="1">
  <pkg-ref id="$id" version="1.0">${root##*/}.pkg</pkg-ref>
  <choices-outline><line choice="$id"/></choices-outline>
  <choice id="$id"><pkg-ref id="$id"/></choice>
</installer-gui-script>
XML
    "$STEVEDORE" product --distribution dist.xml --package "$root.pkg" --mtime 1700000000 --out "$dest/$file" >/dev/null
  fi
  (cd "$dest" && shasum -a 256 "$file" >> SHA256SUMS) || exit 1
}
tool() {
  printf '#!/bin/sh\ntest ! -f "%s/stop" || exit 1\necho x86_64-apple-macos10.9\n' "$w" > "$1"
  chmod 755 "$1"
}
fixtures() {
  prod=clang22
  sub=
  ext=dylib
  case "$host" in
    linux) sub="/$triple"; ext=so ;;
    mac) prod=clang22-cross ;;
  esac
  mkdir -p "src/$prod/bin" "src/llvm22$sub/bin" "src/llvm22$sub/lib" "src/libcxx22/lib$sub"
  echo '-isysroot <CFGDIR>/../SDKs/MacOSX10.9.sdk' > "src/$prod/bin/clang.cfg"
  if [ "$host" != linux ]; then ln -s ../sdk10-9/SDKs "src/$prod/SDKs"; fi
  for t in clang ld64.lld; do tool "src/$prod/bin/$t"; done
  for t in llvm-lipo llvm-otool llvm-nm llvm-strings; do
    tool "src/llvm22$sub/bin/$t"
    ln -s "../../llvm22$sub/bin/$t" "src/$prod/bin/$t"
  done
  echo llvm > "src/llvm22$sub/lib/libLLVM.$ext"
  for t in libc++ libc++abi; do
    if [ "$host" = linux ]; then echo runtime > "src/libcxx22/lib$sub/$t.so.1"
    else echo runtime > "src/libcxx22/lib/$t.1.dylib"; fi
  done
  if [ "$host" != mac109 ]; then
    asset libcxx22 "$c"
    asset llvm22 "$l" --requires "libcxx22>=$c"
  fi
  asset "$prod" "$v" --requires "llvm22>=$l" --requires "libcxx22>=$c"
}
for host in linux mac mac109; do
  mkdir "$host-src"
  ln -s "$host-src" src
  fixtures
  published="$w/releases/Mavergreen/clang-22/releases/download/$v"
  if [ "$host" = linux ]; then
    cp pin/siblings "$published/siblings"
    (cd "$published" && shasum -a 256 siblings >> SHA256SUMS) || exit 1
    mv pin/siblings explicit
    echo tampered > "$published/siblings"
    reject linux 'cannot verify siblings'
    cp explicit "$published/siblings"
    mv explicit pin/siblings
    old=22.1.8-mavericks.51
    asset libcxx22 "$old"
    pins "$old"
    reject linux 'requires libcxx22'
    pins "$c"
    arc="releases/Mavergreen/clang-22/releases/download/$v/clang22-$v-linux-x86_64.tar.gz"
    mv "$arc" "$arc.good"
    echo incomplete > "$arc"
    MAVERGREEN_TAR_CACHE="$w/fresh" reject linux "cannot verify clang22"
    mv "$arc.good" "$arc"
    touch stop
    reject linux probe
    unlink stop
    test ! -e "cache/$v/linux-$l-$c"
  fi
  unlink src
  mv pin/siblings explicit
  result="$(fetch "$host")" || fail "$host cold"
  mv explicit pin/siblings
  test "${result##*/}" = "$prod"
  test -x "$result/bin/llvm-lipo"
  test -f "$result/SDKs/MacOSX10.9.sdk/usr/lib/libSystem.tbd"
  test "$(fetch "$host")" = "$result"
  if [ "$host" = mac ]; then
    mv sdkcache old-sdk
    fetch mac >/dev/null
    [ ! -L sdkcache/MacOSX10.9.sdk/MacOSX10.9.sdk ] || echo nested-sdk >> failures
    mv sdkcache restored-sdk
    export MAVERICKS_SDK_CACHE="$w/new-sdk"
    fetch mac >/dev/null
    fetch mac >/dev/null || echo stale-stamp >> failures
    mv cache original
    cp -pR original cache
    fetch mac >/dev/null || echo restored-cache >> failures
    if [ -f failures ]; then cat failures; fail 'warm recovery'; fi
    mv new-sdk sdkcache
    export MAVERICKS_SDK_CACHE="$w/sdkcache"
    fetch mac >/dev/null
  fi
  if [ "$host" = mac ]; then ln -s "$w/sdkcache/MacOSX10.9.sdk" sdkcache/MacOSX10.9.sdk/MacOSX10.9.sdk; fi
  CLANG22_HOST="$host" sh "$s/archive-clang22.sh" pin "$host.tar.gz" || fail "$host archive"
  if [ "$host" = mac ]; then
    test -L sdkcache/MacOSX10.9.sdk/MacOSX10.9.sdk
    unlink sdkcache/MacOSX10.9.sdk/MacOSX10.9.sdk
  fi
  mkdir "$host-offline"
  tar -xzf "$host.tar.gz" -C "$host-offline"
  mv cache hidden
  mv sdkcache hidden-sdk
  moved="$host-offline/toolchain"
  sh "$s/product-tar.sh" --check-tree "$moved"
  test -f "$moved/$prod/SDKs/MacOSX10.9.sdk/usr/lib/libSystem.tbd"
  "$moved/$prod/bin/clang" --version >/dev/null
  "$moved/$prod/bin/llvm-nm" --version >/dev/null
  test ! -e "$moved/$prod/.mavergreen-tree-verified"
  mv hidden cache
  mv hidden-sdk sdkcache
  touch stop
  reject "$host" 'probe'
  unlink stop
  echo "$host split cache OK"
done
echo changed >> "$result/bin/clang"
reject mac109 'changed cache'
test "$(cat installed/keep)" = unrelated
test "$(cat cache/"$v"/linux/keep)" = legacy
pins ../invalid
reject linux 'siblings'
echo 'clang22-siblings OK'
