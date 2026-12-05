#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/shared-publisher-only.md -- native workflow source recognizes publishing operations at their actual call sites.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-shared-publisher.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows" "$r/build"
release=$r/.github/workflows/release.yml
cat > "$w/release" <<'YAML'
on: push
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - run: |
          echo 'example gh release create v1'
          gh release view "$TAG"
  publish:
    needs: check
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
cp "$w/release" "$release"
git -C "$r" add .github
run() {
 name=$1;want=$2;verdict=$3;status=0
 sh "$here/scripts/policy/workflow/script-location.sh" --contract shared-publisher-only --root "$r" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || { if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi;echo "FAIL: $name exits $status, expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="shared-publisher-only" && $3==want {found=1} END{exit !found}' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
run approved-publisher 0 pass
sed 's/gh release view "$TAG"/gh release create "$TAG"/' "$w/release" > "$release"
run cli-create 1 fail
sed 's/gh release view "$TAG"/gh -R "$GITHUB_REPOSITORY" release upload "$TAG" dist\/x/' "$w/release" > "$release"
run cli-upload 1 fail
sed 's/gh release view "$TAG"/gh api --method POST repos\/Example\/Repo\/releases/' "$w/release" > "$release"
run api-create 1 fail
sed 's|gh release view "$TAG"|gh api repos/Example/Repo/releases -f tag_name="$TAG"|' "$w/release" > "$release"
run api-default-post 1 fail
sed 's|gh release view "$TAG"|gh api repos/Example/Repo/releases --method GET|' "$w/release" > "$release"
run api-read-only 0 pass
sed 's|gh release view "$TAG"|sh -c "$RELEASE_SCRIPT"|' "$w/release" > "$release"
run opaque-shell 2 blocked
sed 's/publish-release.yml@v1/publish-release.yml@development/' "$w/release" > "$release"
run mutable-publisher 1 fail
sed 's|Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|other-org/other-repo/.github/workflows/custom-release.yml@v1|' "$w/release" > "$release"
run arbitrary-publisher 1 fail
cat > "$r/build/release.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
exec gh release create "$TAG"
SCRIPT
git -C "$r" add build
sed 's/gh release view "$TAG"/sh build\/release.sh/' "$w/release" > "$release"
run tracked-wrapper 1 fail
sed 's|Mavergreen/shipyard/.github/workflows/publish-release.yml@v1|./.github/workflows/publish-release.yml|' "$w/release" > "$release"
cat > "$r/.github/workflows/publish-release.yml" <<'YAML'
on: workflow_call
jobs:
 all:
   uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YAML
git -C "$r" add .github
run local-delegator 0 pass
cat > "$r/.github/workflows/publish-release.yml" <<'YAML'
on: workflow_call
jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: softprops/action-gh-release@v3
YAML
run local-release-bypass 1 fail
rm "$r/.github/workflows/publish-release.yml"
git -C "$r" add -u .github
run missing-local-publisher 2 blocked
cp "$w/release" "$release"
mkdir -p "$r/.github/actions/publish"
cat > "$r/.github/actions/publish/action.yml" <<'YAML'
name: local composite
runs:
  using: composite
  steps:
    - shell: bash
      run: |
        case "$RELEASE" in
          yes) gh release upload "$TAG" dist/x ;;
        esac
YAML
git -C "$r" add .github
run composite-release-bypass 1 fail
printf 'PASS: policy-shared-publisher-only\n'
