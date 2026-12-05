#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/target-required.md -- publishing a package depends on a required release-local Mavericks job.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-target-required.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
r=$w/product
mkdir -p "$r/.github/workflows" "$r/build"
release=$r/.github/workflows/release.yml
cat > "$w/direct" <<'YAML'
on: workflow_dispatch
jobs:
  product:
    runs-on: ubuntu-latest
    steps:
      - run: sh build/package.sh
  verify:
    needs: product
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
  publish:
    needs: [product, verify]
    if: needs.product.outputs.publish == 'true'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
cp "$w/direct" "$release"
run() {
 name=$1;want=$2
 git -C "$r" add --all
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/package-source.sh" target-required --root "$r" --snapshot "$w/$name.snapshot" --kind product > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="target-required" {results++;if($3==want)good++} END{exit !(results==1 && good==1)}' "$w/$name.report" ||
  { printf 'FAIL: %s expected %s\n' "$name" "$want";cat "$w/$name.report";exit 1; }
}
run no-package not-applicable
cat > "$r/build/package.sh" <<'PACKAGE'
#!/bin/sh
# platform: host-agnostic
sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root stage --identifier dev.mavergreen.widget dist/widget.pkg
PACKAGE
sed 's|sh build/package.sh|echo source-only|' "$w/direct" > "$release"
run uncalled-package-probe not-applicable
cp "$w/direct" "$r/.github/workflows/ci.yml"
rm "$release"
run package-without-release fail
rm "$r/.github/workflows/ci.yml"
cp "$w/direct" "$release"
run direct pass
public_status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/public.report" || public_status=$?
[ "$public_status" -le 2 ]
sh "$here/scripts/policy/format.sh" validate "$w/public.report"
awk -F '\t' '$1=="result" && $2=="target-required" && $3=="pass" {n++} END{exit n!=1}' "$w/public.report"
sed 's/needs: \[product, verify\]/needs: product/' "$w/direct" > "$release"
run missing-needs fail
printf '## Conformance deviations\n- on-target:desktop: test cannot start Aqua\n' > "$r/INGREDIENTS.md"
run scope-does-not-waive fail
printf '## Conformance deviations\n- on-target: no guest job yet; exit: add a Mavericks VM test\n' > "$r/INGREDIENTS.md"
run scoped-exemption exempt-with-record
printf 'ingredients\n' > "$r/INGREDIENTS.md"
awk '{print} /- uses: Mavergreen\/mavericks-vm@v1/ {print "        continue-on-error: true"}' "$w/direct" > "$release"
run tolerated-guest-failure fail
sed "s/if: needs.product.outputs.publish == 'true'/if: always()/" "$w/direct" > "$release"
run publisher-ignores-failure fail
awk '
 /^  verify:$/ {print;guest=1;next}
 /^  publish:$/ {guest=0}
 !guest {print}
' "$w/direct" > "$w/local"

awk '{print} /^  verify:$/ {print "    uses: ./.github/workflows/guest.yml"}' "$w/local" > "$release"
cat > "$r/.github/workflows/guest.yml" <<'YAML'
on: workflow_call
jobs:
  smoke:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
YAML
run called-local pass
awk '{print} /^  smoke:$/ {print "    if: false"}' "$r/.github/workflows/guest.yml" > "$w/local-skips"
cp "$w/local-skips" "$r/.github/workflows/guest.yml"
run skipped-local-guest fail
sed 's|./.github/workflows/guest.yml|example/demo/.github/workflows/guest.yml@v1|' "$release" > "$w/remote"
cp "$w/remote" "$release"
run uncalled-local fail
printf 'PASS: policy-target-required\n'
