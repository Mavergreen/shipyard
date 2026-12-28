# platform: host-agnostic
# spec: tests/clang22-siblings-test.sh -- sourced by fetch_clang22.sh for explicit split pins.
. "$S/lib/requires.sh"
. "$S/lib/vercmp.sh"

split_asset() {
  case "$host:$1" in
    linux:*) echo "$1-$2-linux-x86_64.tar.gz" ;;
    mac:clang22-cross) echo "mavericks-clang-22-cross-$2.pkg" ;;
    mac109:clang22) echo "mavericks-clang-22-native-$2.pkg" ;;
    *) echo "$1-$2.pkg" ;;
  esac
}

split_digest() {
  repo="$(sh "$S/product-name.sh" repo "$1")" || exit 1
  shipyard_release_sha "${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/$repo/releases/download/$2" "$(split_asset "$1" "$2")"
}

split_unpack() {
  dest="$tree/$1"
  if [ "$host" = linux ]; then
    flag=
    [ "$1" != clang22 ] || flag=--clang22-siblings
    sh "$S/fetch_product_tar.sh" $flag "$1" "$2" "$dest" >/dev/null || die "cannot verify $1 $2"
    stamp="$(cat "$dest/.mavergreen-archive-sha256")"
    [ "$stamp" = "$3 tag=$2${flag:+ split}" ] || die "$1 release changed during fetch"
  else
    sh "$S/fetch_product_pkg.sh" --asset "$(split_asset "$1" "$2")" "$1" "$2" "$dest" >/dev/null || die "cannot verify $1 $2"
    id="$(sh "$S/product-name.sh" identifier "$1")"
    [ "$(cat "$dest.stamp")" = "$id $2 $3" ] || die "$1 release changed during fetch"
  fi
}

split_manifest() {
  plist="$tree/$1/mavergreen.plist"
  [ -f "$plist" ] && [ ! -L "$plist" ] &&
    [ "$("$sd" plist get "$plist" product)" = "$1" ] &&
    [ "$("$sd" plist get "$plist" version)" = "$2" ] || die "wrong manifest for $1 $2"
  shift 2
  [ "$#" -gt 0 ] || return 0
  mavergreen_requires "$sd" "$plist" "$scratch/err" > "$scratch/req" || die "$plist $(cat "$scratch/err")"
  for dep; do
    case "$dep" in llvm22) pin=$llvm ;; libcxx22) pin=$runtime ;; esac
    floor="$(sed -n "s/^$dep>=//p" "$scratch/req")"
    case "$(mavergreen_vercmp "$pin" "$floor")" in
      0|1) : ;;
      *) die "$plist requires $dep>=$floor, pinned $pin" ;;
    esac
  done
}

split_probe() {
  prefix="$tree/$product"
  for tool in clang ld64.lld llvm-lipo llvm-otool llvm-nm llvm-strings; do
    [ -x "$prefix/bin/$tool" ] || die "missing $tool in $prefix"
  done
  sub=
  case "$host" in
    linux) sub=/x86_64-unknown-linux-gnu; ext=so; suffix=so.1 ;;
    *) ext=dylib; suffix=1.dylib ;;
  esac
  for file in "llvm22$sub/lib/libLLVM.$ext" "libcxx22/lib$sub/libc++.$suffix" "libcxx22/lib$sub/libc++abi.$suffix"; do
    [ -s "$tree/$file" ] || die "missing $file"
  done
  for tool in llvm-lipo llvm-otool llvm-nm llvm-strings; do
    [ "$(readlink "$prefix/bin/$tool")" = "../../llvm22$sub/bin/$tool" ] || die "wrong forwarder for $tool"
  done
  target="$("$prefix/bin/clang" --no-default-config -print-target-triple)" &&
    [ "$target" = x86_64-apple-macos10.9 ] &&
    "$prefix/bin/ld64.lld" --version >/dev/null &&
    "$prefix/bin/llvm-nm" --version >/dev/null || die "toolchain probe failed in $prefix"
}

# spec: tests/clang22-siblings-test.sh -- A restored Actions cache has new inodes. Keep a second inventory of names, modes,
#       link targets and file hashes to verify that restore before renewing the fast stamp.
split_inventory() (
  cd "$tree" || exit 1
  if stat -c %i / >/dev/null 2>&1; then set -- -c '%n|%f'; else set -- -f '%N|%p'; fi
  {
    printf '%s\n' "$key"
    find . -mindepth 1 ! -path './.mavergreen-tree-verified*' -exec stat "$@" {} + || exit 1
    find . -type l -exec sh -c 'for l; do printf "%s -> %s\n" "$l" "$(readlink "$l")"; done' x {} + || exit 1
    if command -v sha256sum >/dev/null 2>&1; then set -- sha256sum; else set -- shasum -a 256; fi
    find . -type f ! -path './.mavergreen-tree-verified*' -exec "$@" {} + || exit 1
  } > "$scratch/unsorted"
  LC_ALL=C sort "$scratch/unsorted" > "$scratch/inventory"
)

split_record() {
  split_inventory || die "cannot inventory $tree"
  mv "$scratch/inventory" "$tree/.mavergreen-tree-verified.contents"
  sh "$S/product-tar.sh" --stamp-group "$key" "$tree" || die "cannot record verified group"
}

split_cleanup() {
  [ -z "${scratch:-}" ] || rm -rf "$scratch"
  shipyard_cache_done
}

split_pins() (
  if [ -e "$P/siblings" ] || [ -L "$P/siblings" ]; then
    file="$P/siblings"
  else
    base="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/clang-22/releases/download/$V"
    digest="$(shipyard_release_sha "$base" siblings)" || exit 1
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/clang22-pins.XXXXXX")" || exit 1
    trap 'rm -rf "$tmp"' EXIT
    shipyard_fetch_verified "$base/siblings" "$digest" "$tmp" siblings || die "cannot verify siblings for $V"
    file="$tmp/siblings"
  fi
  # spec: tests/clang22-siblings-test.sh -- All three versions travel together, so a stale file cannot silently follow a compiler bump.
  awk 'NR != 1 || NF != 3 {exit 1}
    {for (i=1;i<=3;i++) if ($i !~ /^22\.[0-9]+\.[0-9]+-mavericks\.[0-9]+$/) exit 1; print $1,$2,$3 }' "$file"
)

fetch_siblings() {
  pins="$(split_pins)" ||
    die "invalid $P/siblings"
  set -- $pins
  [ "$#" = 3 ] && [ "$1" = "$V" ] && [ "${2%-*}" = "${V%-*}" ] && [ "${3%-*}" = "${V%-*}" ] ||
    die "siblings must match clang22 $V and its upstream"
  llvm=$2; runtime=$3
  product=clang22
  [ "$host" != mac ] || product=clang22-cross
  cached
case "$W" in /*) : ;; *) W="$PWD/$W" ;; esac
  scratch="$(mktemp -d "$W/.assembling.XXXXXX")"
  trap split_cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  cs="$(split_digest "$product" "$V")"
  llvm_sha="$(split_digest llvm22 "$llvm")"
  rs="$(split_digest libcxx22 "$runtime")"
  key="$host $V $llvm $runtime $cs $llvm_sha $rs"
  group="$W/$host-$llvm-$runtime"
  tree="$group"
  if [ -e "$group" ] || [ -L "$group" ]; then
    [ -d "$tree" ] && [ ! -L "$tree" ] || die "invalid group $tree"
    if ! sh "$S/product-tar.sh" --trusted "$key" "$tree"; then
      split_inventory && cmp -s "$scratch/inventory" "$tree/.mavergreen-tree-verified.contents" ||
        die "changed cache or release for $group"
      sh "$S/product-tar.sh" --stamp-group "$key" "$tree" || die "cannot verify restored group"
    fi
    sdk_rewired=no
    prepare_sdk "$tree/$product"
    split_probe
    if [ "$sdk_rewired" = yes ]; then split_record; fi
    printf '%s\n' "$prefix"
    return 0
  fi
  tree="$scratch/group"
  mkdir "$tree"
  split_unpack libcxx22 "$runtime" "$rs"
  split_unpack llvm22 "$llvm" "$llvm_sha"
  split_unpack "$product" "$V" "$cs"
  sd="$(sh "$S/fetch_stevedore.sh")"
  if [ -L "$tree/$product/SDKs" ]; then
    [ "$(readlink "$tree/$product/SDKs")" = ../sdk10-9/SDKs ] || die "unexpected SDKs link"
    mkdir -p "$tree/sdk10-9/SDKs"
  fi
  sh "$S/product-tar.sh" --check-tree "$tree"
  split_manifest libcxx22 "$runtime"
  split_manifest llvm22 "$llvm" libcxx22
  split_manifest "$product" "$V" llvm22 libcxx22
  prepare_sdk "$tree/$product"
  split_probe
  split_record
  mv "$tree" "$group"
  printf '%s\n' "$group/$product"
}
