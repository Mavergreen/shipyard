#!/bin/sh
# platform: host-agnostic -- replay controlled execution records and genuine Mach-O headers without running a generator.
# spec: scripts/policy/verify-rosetta-generator-pair.sh -- require two native executions of the same source recipe and byte-identical actual outputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/rosetta-generator-pair.XXXXXX")
trap 'rm -rf "$w"' EXIT
clang=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
LIPO=$clang/bin/llvm-lipo;OTOOL=$clang/bin/llvm-otool;export LIPO OTOOL
commit=8afbd72d42c76b782db33a4634869c6ac123b474
recipe=$w/recipe
printf 'mksnapshot --startup-blob=output\n' > "$recipe"
sha() { sum=$(shasum -a 256 < "$1");printf '%s\n' "${sum%% *}"; }
mkdir "$w/intel" "$w/arm"
# spec: scripts/macho-slices.sh -- fixture headers carry MH_EXECUTE and LC_BUILD_VERSION for the two real architecture readers.
perl -e 'print pack "V*",0xfeedfacf,0x01000007,3,2,1,24,0,0,0x32,24,1,0x0a0900,0x0a0900,0' > "$w/intel/generator"
perl -e 'print pack "V*",0xfeedfacf,0x0100000c,0,2,1,24,0,0,0x32,24,1,0x0b0000,0x0b0300,0' > "$w/arm/generator"
identity() { printf 'identity\t%s\t%s\n' "$@"; }
receipt() {
  dir=$1;arch=$2;version=$3;kernel=$4;generator_arch=${5:-$arch}
  report=$dir/execution.tsv
  {
    printf 'schema\tshipyard-policy/v1\n'
    identity execution-authority none;identity scope native-generator-execution
    identity source-commit "$commit";identity source-snapshot-sha256 "$(sha "$recipe")";identity recipe-sha256 "$(sha "$recipe")"
    identity generator-name mksnapshot;identity generator-arguments-sha256 "$(sha "$recipe")";identity generator-sha256 "$(sha "$dir/generator")"
    identity generator-process-arch "$generator_arch"
    identity output-sha256 "$(sha "$dir/output")";identity execution-log-sha256 "$(sha "$dir/execution.log")";identity process-exit 0
    identity runtime-os Darwin;identity runtime-os-version "$version";identity runtime-kernel "$kernel"
    identity runtime-process-arch "$arch";identity runtime-hardware-arch "$arch"
    printf 'end\t17\n'
  } > "$report"
}
for dir in "$w/intel" "$w/arm";do
  printf 'independently generated snapshot bytes\n' > "$dir/output"
  printf 'fixture retained generator log\n' > "$dir/execution.log"
done
receipt "$w/intel" x86_64 10.9.5 13.4.0
receipt "$w/arm" arm64 26.1 25.1.0
intel_sha=$(sha "$w/intel/execution.tsv")
run() {
  expected=$1;arm_sha=$2;status=0
  sh "$here/scripts/policy/verify-rosetta-generator-pair.sh" "$commit" "$recipe" "$w/intel" "$intel_sha" \
    "$w/arm" "$arm_sha" "$w/compared" > "$w/log" 2>&1 || status=$?
  if [ "$status" != "$expected" ];then
    cat "$w/log" >&2;printf 'FAIL: got exit %s expected %s\n' "$status" "$expected" >&2;exit 1
  fi
  if [ "$status" = 2 ];then [ ! -e "$w/compared" ];else
    sh "$here/scripts/policy/format.sh" validate "$w/compared"
    awk -F '\t' -v rc="$status" '$1=="result" && $2=="rosetta-build-alternative" && $3==(rc==0?"pass":"fail") {n++} END{exit n!=1}' "$w/compared"
    rm "$w/compared"
  fi
}
arm_sha=$(sha "$w/arm/execution.tsv")
run 0 "$arm_sha"
cp "$recipe" "$w/prior-recipe"
printf 'different recipe bytes\n' >> "$recipe"
run 2 "$arm_sha"
mv "$w/prior-recipe" "$recipe"
printf 'different measured bytes\n' > "$w/arm/output"
run 2 "$arm_sha"
receipt "$w/arm" arm64 26.1 25.1.0
run 1 "$(sha "$w/arm/execution.tsv")"
cp "$w/intel/output" "$w/arm/output"
receipt "$w/arm" arm64 26.1 25.1.0 x86_64
run 2 "$(sha "$w/arm/execution.tsv")"
cp "$w/intel/generator" "$w/arm/generator"
receipt "$w/arm" arm64 26.1 25.1.0
run 2 "$(sha "$w/arm/execution.tsv")"
printf 'HostOS=Linux\nCrossCompiling=1\n' > "$w/arm/execution.tsv"
run 2 "$(sha "$w/arm/execution.tsv")"
printf 'PASS: policy-rosetta-generator-pair\n'
