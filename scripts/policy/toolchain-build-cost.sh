#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-toolchain-build-cost-test.sh -- compare paired measured build times and x86_64 driver sizes.
set -eu
LC_ALL=C; export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
. "$scripts/lib/llvm-targets.sh"
blocked() { printf 'toolchain-build-cost: %s\n' "$*" >&2; exit 2; }
[ "$#" = 5 ] || blocked 'use CONTROLS BASE_STAGE BASE_RECEIPT AARCH64_STAGE AARCH64_RECEIPT'
digest() { sum=$(shasum -a 256 < "$1") || return 2; printf '%s\n' "${sum%% *}"; }
[ -f "$1" ] && [ ! -L "$1" ] && [ -s "$1" ] || blocked 'expected physical common build controls'
controls=$(digest "$1") || blocked 'cannot read common build controls'
base=$(CDPATH='' cd "$2" && pwd -P) || blocked 'cannot locate the baseline stage'
candidate=$(CDPATH='' cd "$4" && pwd -P) || blocked 'cannot locate the AArch64 backend stage'
[ "$base" != "$candidate" ] || blocked 'select two separate build stages'
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-build-cost.XXXXXX")
trap 'rm -rf "$w"' EXIT
measure() (
  label=$1; stage=$2; receipt=$3
  driver=$stage/bin/clang-22
  targets=$stage/include/llvm/Config/Targets.def
  [ -f "$receipt" ] && [ ! -L "$receipt" ] || blocked "expected a physical $label measurement receipt"
  [ -f "$driver" ] && [ ! -L "$driver" ] && [ -x "$driver" ] &&
    [ "$(CDPATH='' cd "$stage/bin" && pwd -P)" = "$stage/bin" ] ||
    blocked "expected a physical $label clang-22 executable"
  driver_sha=$(digest "$driver") && target_sha=$(digest "$targets") ||
    blocked "cannot hash the $label executable and target declaration"
  shipyard_llvm_targets "$targets" > "$w/$label.targets" || blocked "cannot read the $label LLVM target declaration"
  cp "$receipt" "$w/$label.receipt" && sh "$here/format.sh" validate "$w/$label.receipt" ||
    blocked "cannot read the $label build measurement receipt"
  if ! awk -F '\t' -v controls="$controls" -v driver="$driver_sha" -v targets="$target_sha" '
    NR==1 || $1=="end" {next}
    $1!="identity" || ++seen[$2]!=1 {bad=1;next}
    {field[$2]=$3;n++}
    END {
      runner=field["runner-identity-sha256"];time=field["wall-seconds"]
      if(bad || n!=5 || length(runner)!=64 || runner~/[^a-f0-9]/ ||
         time!~/^(0|[1-9][0-9]*)$/ || length(time)>9 ||
         field["build-controls-sha256"]!=controls ||
         field["driver-sha256"]!=driver || field["target-table-sha256"]!=targets)exit 2
      print runner,time
    }' "$w/$label.receipt" > "$w/$label.time";then
    blocked "the $label receipt does not bind the controls, driver and target declaration"
  fi
  magic=$(od -An -N4 -tx1 "$driver" | tr -d '[:space:]')
  [ "$magic" = cffaedfe ] || blocked "expected a thin $label x86_64 Mach-O"
  slice=$(sh "$scripts/macho-slices.sh" --require-readable "$driver") ||
    blocked "cannot read the $label Mach-O driver"
  case "$slice" in
    *'
'*) blocked "expected one $label driver slice";;
    'x86_64 EXECUTE '*) ;;
    *) blocked "expected a thin $label x86_64 executable";;
  esac
  bytes=$(wc -c < "$driver" | tr -d '[:space:]')
  [ "$(digest "$driver")" = "$driver_sha" ] && [ "$(digest "$targets")" = "$target_sha" ] &&
    cmp -s "$receipt" "$w/$label.receipt" || blocked "the $label inputs changed during measurement"
  printf '%s %s\n' "$bytes" "$(digest "$w/$label.receipt")" > "$w/$label.size"
)
measure base "$base" "$3"
measure candidate "$candidate" "$5"
read -r base_runner base_seconds < "$w/base.time"
read -r candidate_runner candidate_seconds < "$w/candidate.time"
[ "$base_runner" = "$candidate_runner" ] || blocked 'runner identities differ'
read -r base_bytes base_receipt < "$w/base.size"
read -r candidate_bytes candidate_receipt < "$w/candidate.size"
[ "$(digest "$1")" = "$controls" ] || blocked 'the common build controls changed during comparison'
grep -Fxq X86 "$w/base.targets" && ! grep -Fxq AArch64 "$w/base.targets" &&
  grep -Fxq AArch64 "$w/candidate.targets" || blocked 'select separate x86_64 builds with only the AArch64 backend toggled'
grep -Fxv AArch64 "$w/candidate.targets" > "$w/candidate.shared-targets"
cmp -s "$w/base.targets" "$w/candidate.shared-targets" || blocked 'select separate x86_64 builds with only the AArch64 backend toggled'

status=0; verdict=pass; reason='measured AArch64-backend build stays within the six-hour job cap'; fix=-
if [ "$candidate_seconds" -gt 21600 ]; then
  status=1; verdict=fail; reason='measured AArch64-backend build exceeds the six-hour job cap'
  fix='reduce wall time before merging the backend into the x86_64 slice'
fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tclang22-x86_64-driver-pair\nidentity\texecution-authority\tnone\n'
  printf 'identity\tbuild-controls-sha256\t%s\nidentity\trunner-identity-sha256\t%s\n' "$controls" "$base_runner"
  printf 'identity\tbaseline-receipt-sha256\t%s\nidentity\taarch64-receipt-sha256\t%s\n' "$base_receipt" "$candidate_receipt"
  printf 'identity\tbaseline-wall-seconds\t%s\nidentity\taarch64-wall-seconds\t%s\nidentity\tdelta-wall-seconds\t%s\n' \
    "$base_seconds" "$candidate_seconds" "$((candidate_seconds - base_seconds))"
  printf 'identity\tbaseline-driver-bytes\t%s\nidentity\taarch64-driver-bytes\t%s\nidentity\tdelta-driver-bytes\t%s\n' \
    "$base_bytes" "$candidate_bytes" "$((candidate_bytes - base_bytes))"
  printf 'result\tmerge-cost-recorded\t%s\tclang22-x86_64\t%s\t%s\nend\t13\n' "$verdict" "$reason" "$fix"
} > "$w/report"
sh "$here/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$status"
