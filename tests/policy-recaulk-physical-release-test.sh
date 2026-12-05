#!/bin/sh
# platform: host-agnostic -- replay reviewed package and physical observation inputs without executing package bytes.
# spec: scripts/policy/verify-recaulk-physical-release.sh -- bind a release's exact commit and package to a complete pinned physical report.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/recaulk-physical-release-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/policy"
check=$w/policy/verify-recaulk-physical-release.sh
cp "$here/scripts/policy/verify-recaulk-physical-release.sh" "$here/scripts/policy/format.sh" \
  "$here/scripts/policy/mavericks-runtime-host.sh" "$w/policy"
commit=1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb
package=$w/recaulk-20261201.1.pkg
printf 'ordinary fixture bytes, never executed\n' > "$package"
sha() { sum=$(shasum -a 256 < "$1");printf '%s\n' "${sum%% *}"; }
reviewed=$here/scripts/policy/fixtures/recaulk-20261201.1-physical.tsv
reviewed_sha=$(awk -F '\t' '$1=="physical-report-sha256" {print $2}' "$here/scripts/policy/recaulk-physical-release.pins")
[ "$(sha "$reviewed")" = "$reviewed_sha" ]
sh "$here/scripts/policy/format.sh" validate "$reviewed"
package_sha=$(sha "$package")
identity() { printf 'identity\t%s\t%s\n' "$@"; }
result() { printf 'result\t%s\tpass\t%s\tobserved fixture\t-\n' "$@"; }
header() { printf 'schema\tshipyard-policy/v1\n'; }
complete() { printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$1")" >> "$1"; }
host_identity() { identity runtime-os-version 10.9.5;identity runtime-kernel 13.4.0; }
package_identity() {
  identity package-sha256 "$package_sha";identity product recaulk;identity product-version 20261201.1
}
{
  header;package_identity;host_identity
  identity static-library-sha256 "$package_sha"
  result backfill-api-behavior static
  identity dylib-library-sha256 "$package_sha"
  result backfill-api-behavior dylib
} > "$w/backfill";complete "$w/backfill"
{
  header;package_identity;host_identity
  identity runtime-os Darwin;identity runtime-process-arch x86_64;identity runtime-hardware-arch x86_64
  for name in recaulk-config recaulk-materialize;do
    identity "target-bin-$name-sha256" "$package_sha"
    identity "target-bin-$name-arguments-sha256" "$package_sha"
    identity "target-bin-$name-output-sha256" "$package_sha"
    identity "target-bin-$name-exit" 0
    result target-executables "bin/$name"
  done
} > "$w/bin";complete "$w/bin"
receipt=$w/receipt
{
  header;identity execution-authority none;identity package-sha256 "$package_sha"
  identity physical-model-confirmed-by-operator MacPro6,1;identity runtime-model-observed MacPro6,1
  host_identity;identity runtime-os Darwin;identity runtime-process-arch x86_64;identity runtime-hardware-arch x86_64
  for probe in backfill bin;do
    identity "$probe-receipt-sha256" "$(sha "$w/$probe")"
    awk -F '\t' -v prefix="$probe-" 'BEGIN{OFS="\t"} $1=="identity" {$2=prefix $2;print} $1=="result"{print}' "$w/$probe"
  done
  result target-revalidation recaulk-package
} > "$receipt";complete "$receipt"
pins() {
  {
    printf 'source-commit\t%s\n' "$commit"
    printf 'package-sha256\t%s\n' "$package_sha"
    printf 'physical-report-sha256\t%s\n' "$(sha "$receipt")"
  } > "$w/policy/recaulk-physical-release.pins"
}
pins
run() {
  expected=$1;shift;status=0
  sh "$check" "$@" "$w/output" > "$w/error" 2>&1 || status=$?
  if [ "$status" != "$expected" ];then
    cat "$w/error" >&2;printf 'FAIL: got %s expected %s\n' "$status" "$expected" >&2;exit 1
  fi
  [ "$expected" = 0 ] || [ ! -e "$w/output" ]
}
run 0 "$commit" "$package" "$receipt"
awk -F '\t' '$1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="target-revalidation" && $3=="pass" && $4=="recaulk-20261201.1.pkg" {pass++}
 END{exit !(authority==1 && pass==1)}' "$w/output"
rm "$w/output"
run 2 0000000000000000000000000000000000000000 "$package" "$receipt"
cp "$package" "$w/recaulk-20261202.1.pkg"
run 2 "$commit" "$w/recaulk-20261202.1.pkg" "$receipt"
cp "$package" "$w/original-package"
printf 'repacked bytes\n' >> "$package"
run 2 "$commit" "$package" "$receipt"
mv "$w/original-package" "$package"
cp "$receipt" "$w/original-receipt"
sed 's/MacPro6,1/MacPro7,1/g' "$w/original-receipt" > "$receipt"
run 2 "$commit" "$package" "$receipt"
sed 's/observed fixture/changed evidence/' "$w/original-receipt" > "$receipt"
pins
run 2 "$commit" "$package" "$receipt"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="result" && $2=="target-revalidation" {$3="fail"} {print}' "$w/original-receipt" > "$receipt"
pins
run 2 "$commit" "$package" "$receipt"
printf 'PASS: policy-recaulk-physical-release\n'
