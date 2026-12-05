#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/host-parity-report.sh -- compare three complete host reports against one exact checkout and catalog.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-host-parity-report.XXXXXX");trap 'rm -rf "$w"' EXIT
repo=$w/repo
mkdir -p "$repo/scripts" "$repo/tests"
cp -R "$here/scripts/." "$repo/scripts/"
printf '#!/bin/sh\nprintf "PASS: policy-one\\n"\n' > "$repo/tests/policy-one-test.sh"
git -C "$repo" init -q
git -C "$repo" add -A
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm fixture
revision=$(git -C "$repo" rev-parse HEAD)
tree=$(git -C "$repo" rev-parse 'HEAD^{tree}')
registry=$(shasum -a 256 < "$repo/scripts/policy/registry.tsv" | awk '{print $1}')
code=$(sh "$repo/scripts/policy/code-digest.sh")
write_report() {
 name=$1;os=$2;version=$3;arch=$4;verdict=$5
 case "$name" in linux)kernel=$version;;mavericks)kernel=13.4.0;;modern)kernel=24.0.0;;esac
 {
  printf 'schema\tshipyard-policy/v1\n'
  printf 'identity\tprofile\tpolicy-host-enforcement/v2\nidentity\tcommit\t%s\nidentity\ttree\t%s\n' "$revision" "$tree"
  printf 'identity\tregistry-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$registry" "$code"
  printf 'identity\tos\t%s\nidentity\tos-version\t%s\nidentity\tkernel\t%s\n' "$os" "$version" "$kernel"
  printf 'identity\tprocess-arch\t%s\nidentity\thardware-arch\t%s\n' "$arch" "$arch"
  if [ -n "$verdict" ];then
   printf 'result\thost-policy-one\t%s\tpolicy-one\tfixture\t-\nend\t11\n' "$verdict"
  else
   printf 'end\t10\n'
  fi
 } > "$w/$name.tsv"
}
run() {
 want=$1
 rc=0
 sh "$repo/scripts/policy/host-parity-report.sh" --profile enforcement \
  --linux "$w/linux.tsv" --mavericks "$w/mavericks.tsv" --modern-mac "$w/modern.tsv" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" -eq "$want" ] || { cat "$w/out" "$w/err";echo "FAIL: host parity exit $rc, wanted $want";exit 1; }
}
write_report linux Linux 6.12 x86_64 pass
write_report mavericks Darwin 10.9.5 x86_64 pass
write_report modern Darwin 15.0 arm64 pass
run 0
sh "$repo/scripts/policy/format.sh" validate "$w/out"
awk -F '\t' '$1=="result" && $2=="host-profile-parity" && $3=="pass" {n++}
 END{exit n!=3}' "$w/out"
write_report modern Darwin 15.0 arm64 fail
run 1
grep -q 'host-profile-parity[[:space:]]fail[[:space:]]modern-mac' "$w/out"
awk -F '\t' '$1=="result" && $2=="host-profile-suite" && $3=="fail" && $4=="modern-mac/policy-one" {found=1} END{exit !found}' "$w/out"
write_report modern Darwin 15.0 arm64 ''
run 2
[ ! -s "$w/out" ]
write_report modern Darwin 10.9.5 x86_64 pass
run 2
[ ! -s "$w/out" ]
write_report modern Darwin 15.0 arm64 pass
cp "$w/modern.tsv" "$w/canonical-modern"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="process-arch" {$3="x86_64"} {print}' "$w/canonical-modern" > "$w/modern.tsv"
run 2
[ ! -s "$w/out" ]
cp "$w/canonical-modern" "$w/modern.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="kernel" {$3="24.0.0"} {print}' "$w/mavericks.tsv" > "$w/wrong-kernel"
mv "$w/wrong-kernel" "$w/mavericks.tsv"
run 2
[ ! -s "$w/out" ]
write_report mavericks Darwin 10.9.5 x86_64 pass
sed 's/^identity	commit	.*/identity	commit	0000000000000000000000000000000000000000/' "$w/modern.tsv" > "$w/stale"
mv "$w/stale" "$w/modern.tsv"
run 2
[ ! -s "$w/out" ]
rc=0
sh "$repo/scripts/policy/host-parity-report.sh" --profile enforcement \
  --linux "$w/linux.tsv" --mavericks "$w/mavericks.tsv" > "$w/out" 2> "$w/err" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] && grep -Fq 'missing modern-mac report' "$w/err" ||
  { cat "$w/out" "$w/err"; echo 'FAIL: two measured hosts must never certify three-host parity'; exit 1; }
printf 'PASS: policy-host-parity-report\n'
