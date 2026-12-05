#!/bin/sh
# platform: host-agnostic -- create two actual thin Mach-O drivers with the pinned compiler.
# spec: scripts/policy/toolchain-build-cost.sh -- pair independent measurements without applying a size gate.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-cost-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
cc=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
export LIPO=$cc/bin/llvm-lipo OTOOL=$cc/bin/llvm-otool
checker=$scripts/policy/toolchain-build-cost.sh
targets=include/llvm/Config/Targets.def
driver=bin/clang-22
digest() { sum=$(shasum -a 256 < "$1"); printf '%s\n' "${sum%% *}"; }
mkdir -p "$w/base/bin" "$w/base/include/llvm/Config" "$w/with/bin" "$w/with/include/llvm/Config"
printf 'runner and compiler profile fixture\n' > "$w/runner"
printf 'source, recipe, dependency pins and shared build settings fixture\n' > "$w/controls"
printf 'unrelated builder profile\n' > "$w/unpaired"
printf 'LLVM_TARGET(X86)\nLLVM_TARGET(RISCV)\n' > "$w/base/$targets"
printf 'LLVM_TARGET(AArch64)\nLLVM_TARGET(RISCV)\nLLVM_TARGET(X86)\n' > "$w/with/$targets"
printf 'int main(void) { return 0; }\n' > "$w/main.c"
"$cc/bin/clang" --no-default-config -nostdlib -fuse-ld=lld --ld-path="$cc/bin/ld64.lld" \
 --target=x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/base/$driver"
cp -p "$w/base/$driver" "$w/with/$driver"
dd if=/dev/zero bs=8192 count=1 >> "$w/with/$driver" 2>/dev/null
receipt() {
  printf 'schema\tshipyard-policy/v1\nidentity\tbuild-controls-sha256\t%s\nidentity\trunner-identity-sha256\t%s\n' \
    "$(digest "$w/controls")" "$(digest "$w/$3")"
  printf 'identity\twall-seconds\t%s\nidentity\tdriver-sha256\t%s\nidentity\ttarget-table-sha256\t%s\nend\t5\n' \
    "$2" "$(digest "$w/$1/$driver")" "$(digest "$w/$1/$targets")"
}
run() {
  status=0
  sh "$checker" "$w/controls" "$w/base" "$w/base.receipt" "$w/with" "$w/with.receipt" > "$w/report" 2> "$w/error" || status=$?
  if [ "$status" != "$1" ];then
    cat "$w/error" "$w/report" >&2
    printf 'FAIL: expected build cost exit %s, got %s\n' "$1" "$status" >&2
    exit 1
  fi
  if [ "$status" = 2 ];then [ ! -s "$w/report" ];else sh "$scripts/policy/format.sh" validate "$w/report";fi
}
receipt base 19000 runner > "$w/base.receipt"
receipt with 21600 runner > "$w/with.receipt"
run 0
awk -F '\t' '
 $1=="identity" && $2=="delta-wall-seconds" && $3==2600 {time++}
 $1=="identity" && $2=="delta-driver-bytes" && $3==8192 {bytes++}
 $1=="result" && $2=="merge-cost-recorded" && $3=="pass" {pass++}
 END {exit time!=1 || bytes!=1 || pass!=1}
' "$w/report"
receipt with 21601 runner > "$w/with.receipt"
run 1
awk -F '\t' '$1=="result" && $2=="merge-cost-recorded" && $3=="fail"{n++}END{exit n!=1}' "$w/report"
receipt with 18000 unpaired > "$w/with.receipt"
run 2
grep -Fq 'runner identities differ' "$w/error"
receipt with 18000 runner > "$w/with.receipt"
printf 'LLVM_TARGET(ARM)\n' >> "$w/with/$targets"
run 2
grep -Fq 'does not bind' "$w/error"
receipt with 18000 runner > "$w/with.receipt"
run 2
grep -Fq 'only the AArch64 backend' "$w/error"
printf 'LLVM_TARGET(X86)\nLLVM_TARGET(RISCV)\nLLVM_TARGET(AArch64)\n' > "$w/with/$targets"
receipt with 18000 runner > "$w/with.receipt"
printf 'different linked bytes\n' >> "$w/with/$driver"
run 2
grep -Fq 'does not bind' "$w/error"
receipt with 18000 runner > "$w/with.receipt"
run 0
awk -F '\t' '$1=="identity" && $2=="delta-wall-seconds" && $3==-1000{n++}END{exit n!=1}' "$w/report"
printf 'PASS: policy-toolchain-build-cost\n'
