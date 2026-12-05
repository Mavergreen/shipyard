#!/bin/sh
# platform: host-agnostic -- use the pinned cross compiler to create both fixture slices.
# spec: scripts/policy/toolchain-fat-driver.sh -- compare the package's actual driver to exact thin build inputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/fat-driver-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
export SOURCE_DATE_EPOCH=1700000000
cc=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
if ! "$cc/bin/clang" -print-targets | grep -q aarch64;then
  echo 'SKIP: the driver fixture needs an arm64 linker backend'
  exit 77
fi
export LIPO=$cc/bin/llvm-lipo OTOOL=$cc/bin/llvm-otool
product=usr/local/mavergreen/clang22
target_file=include/llvm/Config/Targets.def
driver=bin/clang-22
for prefix in "$w/x86" "$w/arm" "$w/stage/$product";do
  mkdir -p "$prefix/bin" "$prefix/include/llvm/Config"
  printf 'LLVM_TARGET(X86)\nLLVM_TARGET(AArch64)\n' > "$prefix/$target_file"
  ln -s clang-22 "$prefix/bin/clang"
done
compile() {
  printf 'int main(void) { return %s; }\n' "$4" > "$w/main.c"
  "$cc/bin/clang" --no-default-config -nostdlib -fuse-ld=lld --ld-path="$cc/bin/ld64.lld" \
    --target="$2-apple-macos$3" -Wl,-e,_main "-Wl,-platform_version,macos,$3,$5" "$w/main.c" -o "$1"
}
compile "$w/x86/$driver" x86_64 10.9 0 10.9
compile "$w/arm/$driver" arm64 11.0 0 11.3
compile "$w/alternate" x86_64 10.9 17 10.9
compile "$w/wrong-sdk" arm64 11.0 0 12.0
prefix=$w/stage/$product
identifier=$(sh "$scripts/product-name.sh" identifier clang22)
merge() { "$LIPO" -create "$1" "$2" -output "$prefix/$driver"; }
package() {
  rm -f "$w/component.pkg" "$w/product.pkg"
  sh "$scripts/build_component_pkg.sh" --root "$w/stage" --identifier "$identifier" --version 22.1.8-mavericks.38 \
    --install-location / --out "$w/component.pkg" > "$w/pack.log" 2>&1 || { cat "$w/pack.log" >&2;exit 1; }
  sh "$scripts/set_install_floor.sh" --identifier "$identifier" --title Clang --base-version 1.0.3 \
    --host-arch "$1" --min-os "${2:-10.9.5}" --component "$w/component.pkg" --out "$w/product.pkg" >> "$w/pack.log" 2>&1 ||
    { cat "$w/pack.log" >&2;exit 1; }
}
check() {
  status=0
  sh "$scripts/policy/toolchain-fat-driver.sh" "$w/product.pkg" "$w/x86" "$w/arm" > "$w/proof" 2> "$w/error" || status=$?
  if [ "$status" != "$1" ] || { [ -n "$2" ] && ! grep -Fq "$2" "$w/error"; };then
    cat "$w/proof" "$w/error" >&2
    printf 'FAIL: expected exit %s and %s, got %s\n' "$1" "$2" "$status" >&2
    exit 1
  fi
  [ "$status" = 0 ] || [ ! -s "$w/proof" ]
}
merge "$w/x86/$driver" "$w/arm/$driver"
package arm64,x86_64
check 0 ''
awk -F '\t' '
 $1=="package-sha256" && length($2)==64 {pkg++}
 $1=="target" {targets[$2]++}
 $1=="host-slice" && length($5)==64 {slice[$2]=$3 " " $4}
 END {exit !(pkg==1 && targets["X86"]==1 && targets["AArch64"]==1 &&
            slice["x86_64"]=="10.9 10.9" && slice["arm64"]=="11.0 11.3")}
' "$w/proof"

# spec: scripts/policy/toolchain-fat-driver.sh -- register the release-facing typed report for completed checks.
typed_check() {
  status=0
  sh "$scripts/policy/toolchain-fat-driver.sh" --report "$w/product.pkg" "$w/x86" "$w/arm" > "$w/typed" 2> "$w/error" || status=$?
  [ "$status" = "$1" ] && sh "$scripts/policy/format.sh" validate "$w/typed" ||
    { cat "$w/typed" "$w/error" >&2;exit 1; }
  awk -F '\t' -v verdict="$2" '$1=="result" && $2=="toolchain-fat-host" && $3==verdict{ok=1} END{exit !ok}' "$w/typed"
}
typed_check 0 pass
awk -F '\t' '$1=="identity" && $2~/^(x86_64|arm64)-slice-sha256$/ && length($3)==64{n++} END{exit n!=2}' "$w/typed"

printf 'LLVM_TARGET(X86)\n' > "$w/x86/$target_file"
check 1 'host build target declarations differ'
cp "$w/arm/$target_file" "$w/x86/$target_file"
rm "$w/x86/$target_file"
ln -s "$w/arm/$target_file" "$w/x86/$target_file"
check 2 'cannot read a physical x86_64 build target declaration'
rm "$w/x86/$target_file"
cp "$w/arm/$target_file" "$w/x86/$target_file"
package x86_64
check 1 'distribution must admit x86_64 and arm64 at 10.9.5'
typed_check 1 fail
grep -Fqx "$(printf 'identity\tdistribution-host-architectures\tx86_64')" "$w/typed"
package x86_64,arm64 10.10
check 1 'distribution must admit x86_64 and arm64 at 10.9.5'
cp "$w/x86/$driver" "$prefix/$driver"
package x86_64,arm64
check 1 'the packaged driver must be one executable with x86_64 and arm64 slices'
merge "$w/x86/$driver" "$w/arm/$driver"
printf 'LLVM_TARGET(X86)\n' > "$prefix/$target_file"
package x86_64,arm64
check 1 'packaged target declaration differs from its host builds'
cp "$w/arm/$target_file" "$prefix/$target_file"
merge "$w/alternate" "$w/arm/$driver"
package x86_64,arm64
check 1 'packaged x86_64 driver slice differs from its host build'
cp "$w/wrong-sdk" "$w/arm/$driver"
merge "$w/x86/$driver" "$w/arm/$driver"
package x86_64,arm64
check 1 'arm64 records minos 11.0 sdk 12.0'
printf 'PASS: policy-toolchain-fat-driver\n'
