#!/bin/sh
# platform: host-agnostic
# spec: scripts/product-tar.sh -- verified sibling links belong only to a split Linux clang22
set -eu
s="$(cd "$(dirname "$0")/../scripts" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/clang-links.XXXXXX")"
trap 'rm -rf "$w"' EXIT
cd "$w"
top=opt/mavergreen/clang22
llvm=llvm22/x86_64-unknown-linux-gnu/bin
mkdir -p "$top/bin" "$llvm"
touch "$llvm/llvm-ar"
pack() {
  ln -s "$1" "$top/bin/llvm-ar"
  tar -czf test.tar.gz opt
  unlink "$top/bin/llvm-ar"
}
unpack() { sh "$s/product-tar.sh" --top "$top" "$@" test.tar.gz key clang22; }
refuse() {
  if unpack "$@" 2>err; then echo 'unexpectedly accepted link' >&2; exit 1; fi
  grep -q 'symlink escapes product' err || { cat err >&2; exit 1; }
}
pack "../../$llvm/llvm-ar"
refuse
unpack --clang22-siblings
test -f clang22/bin/llvm-ar
mv clang22 good
pack "../../$llvm/other"
touch "$llvm/other"
refuse --clang22-siblings
pack "../../$llvm/llvm-ar"
unlink "$llvm/llvm-ar"
refuse --clang22-siblings
ln -s ../../../test.tar.gz "$llvm/llvm-ar"
refuse --clang22-siblings
unlink "$llvm/llvm-ar"
mkdir llvm22/bin
touch llvm22/bin/llvm-ar
ln -s ../../bin/llvm-ar "$llvm/llvm-ar"
refuse --clang22-siblings
echo 'clang22-links OK'
