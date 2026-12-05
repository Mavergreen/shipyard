#!/bin/sh
# platform: host-agnostic -- replay selected caller-trusted native executions without starting either generator.
# spec: tests/policy-rosetta-generator-pair-test.sh -- compare exact source and recipe, native process and tool identities, and retained outputs.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
blocked() { printf 'verify-rosetta-generator-pair: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
hex() {
  case "$1" in ''|*[!a-f0-9]*) return 1;;esac
  [ "${#1}" = "$2" ]
}
[ "$#" = 7 ] || blocked 'usage: verify-rosetta-generator-pair.sh SOURCE_COMMIT RECIPE MAVERICKS_DIR MAVERICKS_RECEIPT_SHA256 ARM64_DIR ARM64_RECEIPT_SHA256 NEW_REPORT'
commit=$1;recipe=$2;intel_hash=$4;arm_hash=$6;out=$7
hex "$commit" 40 && hex "$intel_hash" 64 && hex "$arm_hash" 64 || blocked 'invalid selected source or execution receipt digest'
[ "$intel_hash" != "$arm_hash" ] || blocked 'select independent execution receipts'
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
artifact_name() { case "$1" in execution-log)printf 'execution.log\n';;*)printf '%s\n' "$1";;esac; }
regular "$recipe" || blocked 'select a regular retained recipe'
[ -d "$3" ] && [ ! -L "$3" ] && [ -d "$5" ] && [ ! -L "$5" ] || blocked 'select two physical evidence directories'
intel=$(CDPATH='' cd "$3" && pwd -P) && arm=$(CDPATH='' cd "$5" && pwd -P) || blocked 'cannot resolve the evidence directories'
[ "$intel" != "$arm" ] || blocked 'select distinct evidence directories'
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot resolve the report directory'
case "$parent/" in "$intel/"*|"$arm/"*)blocked 'select a report path outside the input evidence';;esac
out=$parent/$(basename "$out")
[ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new report path'
w=$(mktemp -d "$parent/.native-generator-pair.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
recipe_sha=$(digest "$recipe") || blocked 'cannot hash the selected recipe'

read_evidence() (
  input=$1;receipt_hash=$2;sub=$3;arch=$4
  mkdir "$sub"
  for path in execution.tsv generator output execution.log;do
    regular "$input/$path" || blocked "missing regular evidence: $arch/$path"
  done
  cp "$input/execution.tsv" "$sub/execution.tsv" || blocked "cannot freeze the $arch receipt"
  [ "$(digest "$sub/execution.tsv")" = "$receipt_hash" ] || blocked "the $arch execution receipt digest differs"
  sh "$here/format.sh" validate "$sub/execution.tsv" || blocked "the $arch execution receipt is incomplete"
  awk -F '\t' -v commit="$commit" -v recipe="$recipe_sha" -v arch="$arch" '
    function hash(value){return length(value)==64 && value~/^[a-f0-9]+$/}
    NR==1 || $1=="end" {next}
    $1!="identity" || seen[$2]++ {bad=1;next}
    {v[$2]=$3;n++}
    END {
      if(n!=17 || v["scope"]!="native-generator-execution" || v["execution-authority"]!="none" ||
         v["source-commit"]!=commit || v["recipe-sha256"]!=recipe || v["process-exit"]!="0" ||
         v["generator-name"]!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || !hash(v["source-snapshot-sha256"]) ||
         !hash(v["generator-arguments-sha256"]) || !hash(v["generator-sha256"]) || !hash(v["output-sha256"]) ||
         !hash(v["execution-log-sha256"]) || v["generator-process-arch"]!=arch ||
         v["runtime-hardware-arch"]!=arch || v["runtime-process-arch"]!=arch)bad=1
      if(bad)exit 2
      printf "%s\t%s\t%s\t%s\t%s\n",v["runtime-os"],v["runtime-os-version"],v["runtime-kernel"],v["runtime-process-arch"],v["runtime-hardware-arch"]
    }
  ' "$sub/execution.tsv" > "$sub/host" || blocked "the $arch receipt does not establish the selected native generator execution"
  tab=$(printf '\t')
  IFS="$tab" read -r os version kernel process hardware < "$sub/host" || blocked "cannot read the $arch execution host"
  case "$arch" in
    x86_64) sh "$here/mavericks-runtime-host.sh" "$os" "$version" "$kernel" "$process" "$hardware" || blocked 'the Intel execution lacks native Mavericks evidence';;
    arm64)
      awk -v os="$os" -v version="$version" -v kernel="$kernel" 'BEGIN{
        exit !(os=="Darwin" && version~/^[0-9]+([.][0-9]+)*$/ && version+0>=11 &&
            kernel~/^[0-9]+([.][0-9]+)+$/ && kernel+0>=20)
      }' || blocked 'the arm64 execution lacks native macOS evidence';;
  esac
  for kind in generator output execution-log;do
    path=$(artifact_name "$kind")
    claimed=$(awk -F '\t' -v key="$kind-sha256" '$1=="identity" && $2==key{print $3}' "$sub/execution.tsv")
    measured=$(digest "$input/$path") || blocked "cannot hash $arch/$path"
    [ "$measured" = "$claimed" ] || blocked "the $arch $path bytes differ from the execution receipt"
    printf '%s\n' "$measured" > "$sub/$kind.sha"
  done
  sh "$scripts/macho-slices.sh" --require-readable "$input/generator" > "$sub/slices" || blocked "cannot read the $arch generator binary"
  awk -v arch="$arch" 'NF!=4 || $2!="EXECUTE"{bad=1} $1==arch {n++} END{exit bad || n!=1}' "$sub/slices" ||
    blocked "the measured generator lacks its claimed $arch executable slice"
  awk -F '\t' '$1=="identity" && $2~/^(generator-name|generator-arguments-sha256|source-snapshot-sha256)$/ {print}' \
    "$sub/execution.tsv" > "$sub/common.raw"
  sort "$sub/common.raw" > "$sub/common"
)
still_measured() (
  regular "$1/execution.tsv" && cmp -s "$1/execution.tsv" "$2/execution.tsv" || exit 2
  for kind in generator output execution-log;do
    path=$1/$(artifact_name "$kind")
    regular "$path" && [ "$(digest "$path")" = "$(cat "$2/$kind.sha")" ] || exit 2
  done
)
read_evidence "$intel" "$intel_hash" "$w/intel" x86_64 || exit 2
read_evidence "$arm" "$arm_hash" "$w/arm" arm64 || exit 2
cmp -s "$w/intel/common" "$w/arm/common" || blocked 'the executions use different generator names, arguments or source snapshots'
regular "$recipe" && [ "$(digest "$recipe")" = "$recipe_sha" ] && still_measured "$intel" "$w/intel" && still_measured "$arm" "$w/arm" ||
  blocked 'the recipe or execution evidence changed during verification'
status=0;verdict=pass;detail='the two independently observed native generators produced identical output bytes';next=-
if ! cmp -s "$w/intel/output.sha" "$w/arm/output.sha";then
  status=1;verdict=fail;detail='the two independently observed native generators produced different output bytes'
  next='inspect the two retained generator outputs'
fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tscope\tnative-generator-output-comparison\n'
  printf 'identity\treceipt-trust\tcaller-supplied\nidentity\tsource-commit\t%s\nidentity\trecipe-sha256\t%s\n' "$commit" "$recipe_sha"
  cat "$w/intel/common"
  printf 'identity\tmavericks-receipt-sha256\t%s\nidentity\tarm64-receipt-sha256\t%s\n' "$intel_hash" "$arm_hash"
  printf 'identity\tmavericks-output-sha256\t%s\nidentity\tarm64-output-sha256\t%s\n' "$(cat "$w/intel/output.sha")" "$(cat "$w/arm/output.sha")"
  printf 'result\trosetta-build-alternative\t%s\tnative-generator-pair\t%s\t%s\nend\t13\n' "$verdict" "$detail" "$next"
} > "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the generator comparison report'
pending=$(mktemp "$out.pending.XXXXXX") || blocked 'cannot stage the new report'
cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot publish the generator comparison report'
exit "$status"
