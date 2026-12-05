#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/artifact-gate-wired.md -- validate the exact package directory before it is collected for publication.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-artifact-gate.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
cat > "$w/release" <<'YAML'
on: push
jobs:
  package:
    runs-on: ubuntu-latest
    env:
      VERSION: 1.0.0
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root stage --identifier dev.mavergreen.widget dist/widget.pkg
      - run: |
          set -eu
          sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$VERSION" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"
          ls -l dist
      - uses: actions/upload-artifact@v7
        with:
          name: widget-dist
          path: dist
  publish:
    needs: package
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      artifact: widget-dist
YAML
cp "$w/release" "$release"
git -C "$r" add .github
run() {
 name=$1;want=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/package-source.sh" artifact-gate-wired --root "$r" --snapshot "$w/$name.snapshot" --kind product > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="artifact-gate-wired" {total++;if($3==want)found++} END{exit total!=1 || found!=1}' "$w/$name.report" || { cat "$w/$name.report"; exit 1; }
}
run required-gate pass
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/public" || status=$?
[ "$status" -le 2 ]
sh "$here/scripts/policy/format.sh" validate "$w/public"
awk -F '\t' '$1=="result" && $2=="artifact-gate-wired" && $3=="pass" {found=1} END{exit !found}' "$w/public" || { cat "$w/public";exit 1; }
sed 's/artifact-facts.sh" dist/artifact-facts.sh" staging/' "$w/release" > "$release"
run wrong-directory fail
sed 's/check-artifact-conformance.sh"$/check-artifact-conformance.sh" || true/' "$w/release" > "$release"
run masked-check fail
sed 's/check-artifact-conformance.sh"$/check-artifact-conformance.sh" --before-sign-request plan --inventory inventory/' "$w/release" > "$release"
run planning-does-not-judge-final-bytes fail
sed 's/ls -l dist/cp stale.pkg dist\/widget.pkg/' "$w/release" > "$release"
run mutated-after-check fail
sed 's/path: dist/path: staging/' "$w/release" > "$release"
run different-upload fail
sed '/    needs: package/d' "$w/release" > "$release"
run unbound-publisher fail
sed 's/artifact: widget-dist/artifact: other-dist/' "$w/release" > "$release"
run different-artifact fail
sed 's/install@v1/install@development/' "$w/release" > "$release"
run unverified-install fail
sed 's|Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|./.github/workflows/publish-release.yml|' "$w/release" > "$release"
cat > "$r/.github/workflows/publish-release.yml" <<'YAML'
on: workflow_call
jobs:
  publish:
    runs-on: ubuntu-latest
    steps: [{run: echo ignored artifact input}]
YAML
git -C "$r" add .github/workflows/publish-release.yml
run unverified-local-publisher fail
git -C "$r" rm -qf .github/workflows/publish-release.yml
sed 's|Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|example/fork/.github/workflows/publish-release.yml@v1|' "$w/release" > "$release"
run unknown-publisher blocked
cat > "$w/runtime-dist" <<'YAML'
on: push
jobs:
  version:
    runs-on: ubuntu-latest
    outputs:
      tag: ${{ steps.resolve.outputs.tag }}
      publish: ${{ steps.resolve.outputs.publish }}
    steps:
      - id: resolve
        run: printf 'tag=v1.0.0\npublish=yes\n' >> "$GITHUB_OUTPUT"
  package:
    needs: version
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: |
          set -eu
          base="$RUNNER_TEMP/mm-build"
          {
            echo "MAVERICKS_BUILD_ROOT=$base"
            echo "DIST=$base/dist"
          } >> "$GITHUB_ENV"
      - run: sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root stage --identifier dev.mavergreen.widget "$DIST/widget.pkg"
      - run: |
          set -eu
          facts="$(sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" "$DIST" "${{ needs.version.outputs.tag }}")"
          printf '%s\n' "$facts" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"
      - if: needs.version.outputs.publish == 'yes'
        run: sh "$SHIPYARD_SCRIPTS/assert_appcast_upgradeable.sh" --appcast "$DIST/widget.xml" --version "${{ needs.version.outputs.tag }}"
      - uses: actions/upload-artifact@v7
        with:
          name: widget-dist
          path: |
            ${{ env.DIST }}/*.pkg
            ${{ runner.temp }}/mm-build/dist/*.xml
            ${{ env.DIST }}/RELEASE_NOTES.md
  publish:
    needs: package
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      artifact: widget-dist
YAML
cp "$w/runtime-dist" "$release"
run bound-runtime-dist pass
sed 's|\${{ env.DIST }}/\*\.pkg|@temp/mm-build/dist/*.pkg|' "$w/runtime-dist" > "$release"
run fake-runner-temp-alias fail
sed 's|run: sh "$SHIPYARD_SCRIPTS/assert_appcast_upgradeable.sh".*|run: sh build/make-metadata.sh "$DIST"|' "$w/runtime-dist" > "$release"
run unresolved-intervening-change blocked
printf '\n## Conformance deviations\n\n- artifact-conformance:.github/workflows/release.yml: The retired package path remains loadable while migration completes.\n' >> "$r/INGREDIENTS.md"
run scoped-exception exempt-with-record
git -C "$r" rm -qf .github/workflows/release.yml
mkdir -p "$r/build"
cat > "$r/build/package.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root stage --identifier dev.mavergreen.widget dist/widget.pkg
SCRIPT
git -C "$r" add build/package.sh
run no-authored-release not-applicable
printf 'PASS: policy-artifact-gate-wired\n'
