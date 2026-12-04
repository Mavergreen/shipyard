#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/self-tooling.sh -- production release and scan definitions use the tested Shipyard commit.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/self-tooling.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
for file in release publish-release scan-for-key linux-host;do
 cp "$here/.github/workflows/$file.yml" "$r/.github/workflows/"
done
run() {
 want=$1;name=$2
 git -C "$r" add .
 rc=0;sh "$here/scripts/policy/workflow/self-tooling.sh" --root "$r" --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";[ ! -f "$w/$name.report" ] || cat "$w/$name.report";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
release="$r/.github/workflows/release.yml"
publish="$r/.github/workflows/publish-release.yml"
scan="$r/.github/workflows/scan-for-key.yml"
linux="$r/.github/workflows/linux-host.yml"
run 0 actual-shipyard-release
awk -F '\t' '$1=="result" && $2=="self-tooling-tested" && $3=="pass" {n++} END{exit n!=3}' "$w/actual-shipyard-release.report"
sed 's|uses: ./[.]github/workflows/publish-release.yml|uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|' "$here/.github/workflows/release.yml" > "$release"
run 1 previous-publisher
sed 's/shipyard-ref: .*/shipyard-ref: v1/' "$here/.github/workflows/release.yml" > "$release"
run 1 previous-caller-ref
sed 's/shipyard-ref: .*/shipyard-ref: github.sha/' "$here/.github/workflows/release.yml" > "$release"
run 1 literal-sha-expression
sed 's/version-check, build, linux, scan/version-check, build, scan/' "$here/.github/workflows/release.yml" > "$release"
run 1 missing-linux-gate
awk '/^  [a-z-]+:$/ {publish=($1=="publish:")} publish && /^    if: / {sub(/^    if: /,"    if: always() || ")} {print}' "$here/.github/workflows/release.yml" > "$release"
run 1 bypass-linux-gate
cp "$here/.github/workflows/release.yml" "$release"
sed 's/ref: .*inputs.shipyard-ref.*/ref: v1/' "$here/.github/workflows/publish-release.yml" > "$publish"
run 1 previous-publish-checkout
cp "$here/.github/workflows/publish-release.yml" "$publish"
sed 's/ref: .*inputs.shipyard-ref.*/ref: v1/' "$here/.github/workflows/scan-for-key.yml" > "$scan"
run 1 previous-scan-checkout
cp "$here/.github/workflows/scan-for-key.yml" "$scan"
sed 's/run-repo-tests.sh --strict-host/run-repo-tests.sh/' "$here/.github/workflows/linux-host.yml" > "$linux"
run 1 ignored-linux-suites
printf 'PASS: policy-self-tooling\n'
