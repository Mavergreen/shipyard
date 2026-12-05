#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/registry-member.md -- bind native package production to the actual repository and shared registry.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-registry-member.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
unset GITHUB_REPOSITORY
policy_fixture "$r"
mkdir -p "$r/.github/workflows" "$r/build"
wf=$r/.github/workflows/release.yml
cat > "$wf" <<'YAML'
on: push
jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - name: A package example is prose
        run: echo 'pkgbuild is a producer; build/package.sh writes a .pkg'
YAML
git -C "$r" remote add origin https://github.com/Example/shipyard.git
git -C "$r" add .github
run() {
 name=$1;wanted=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/package-source.sh" registry-member --root "$r" --snapshot "$w/$name.snapshot" --kind product > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v wanted="$wanted" '$1=="result" && $2=="registry-member" {total++;if($3==wanted)found++} END{exit total!=1 || found!=1}' "$w/$name.report" || { cat "$w/$name.report"; exit 1; }
}
run prose-only not-applicable
cat > "$r/build/package.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root stage --identifier dev.mavergreen.shipyard dist/shipyard.pkg
SCRIPT
git -C "$r" add build/package.sh
run registered pass
git -C "$r" remote set-url origin https://github.com/Example/unknown-shipyard-product
run unregistered fail
cp "$r/INGREDIENTS.md" "$w/ingredients"
printf '\n## Conformance deviations\n\n- product-layout:.github/workflows/release.yml: Adopt a registered layout when the product splits.\n' >> "$r/INGREDIENTS.md"
run scoped-layout exempt-with-record
cp "$w/ingredients" "$r/INGREDIENTS.md"
printf '\n## Conformance deviations\n\n- pkg-builder-library: This repository holds the package helper for its registered consumers.\n' >> "$r/INGREDIENTS.md"
run library exempt-with-record
cp "$wf" "$w/workflow"
printf '%s\n' '      - run: sh "$UNKNOWN_WRAPPER"' >> "$wf"
run unknown-library-path blocked
cp "$w/workflow" "$wf"
cat > "$r/build/wrapper.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
exec sh build/package.sh
SCRIPT
git -C "$r" add build/wrapper.sh
printf '%s\n' '      - run: sh build/wrapper.sh' >> "$wf"
run active-library fail
git -C "$r" remote remove origin
run no-repository-identity not-applicable
GITHUB_REPOSITORY=Example/shipyard run declared-ci-repository fail
cp "$w/ingredients" "$r/INGREDIENTS.md"
GITHUB_REPOSITORY=Example/shipyard run registered-ci-repository pass
git -C "$r" remote add origin https://github.com/Example/shipyard.git
GITHUB_REPOSITORY=Example/another run conflicting-ci-repository blocked
unset GITHUB_REPOSITORY
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/public" || status=$?
[ "$status" -le 2 ]
sh "$here/scripts/policy/format.sh" validate "$w/public"
awk -F '\t' '$1=="result" && $2=="registry-member" && $3=="pass" {found=1} END{exit !found}' "$w/public" || { cat "$w/public";exit 1; }
printf 'PASS: policy-registry-member\n'
