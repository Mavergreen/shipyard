#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/notes-early.md and scripts/policy/explain/pins-early.md -- exact shared source gates must precede expensive runner allocation.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-linux-early.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
workflow=$r/.github/workflows/release.yml
cat > "$w/release" <<'YAML'
on: push
jobs:
  cheap:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        run: |
          set -eu
          tag="$(sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget)"
          printf 'tag=%s\n' "$tag" >> "$GITHUB_OUTPUT"
      - env:
          TAG: ${{ steps.ver.outputs.tag }}
        run: |
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$TAG" --version "$TAG" \
            --product Widget --min-os 10.9.5 --out "$RUNNER_TEMP/RELEASE_NOTES.md"
      - run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh" .github/workflows/pin-updates.yml
  worker:
    needs: cheap
    runs-on: macos-latest
    steps: [{run: build}]
YAML
cp "$w/release" "$workflow"
cat > "$r/.github/workflows/pin-updates.yml" <<'YAML'
on:
  push:
    branches: [main]
    paths: [components/widget/version]
jobs:
  dispatch:
    permissions: {actions: write, contents: read}
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
YAML
git -C "$r" add .github
run() {
 id=$1;want=$2;verdict=$3;name=$4;rc=0
 sh "$here/scripts/policy/workflow/linux-gates.sh" --contract "$id" --root "$r" --out "$w/$name.report" || rc=$?
 [ "$rc" = "$want" ] || { if [ -r "$w/$name.report" ];then cat "$w/$name.report";fi;echo "FAIL: $name returned $rc, expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v id="$id" -v want="$verdict" '$1=="result" && $2==id && $3==want {found=1} END{exit !found}' "$w/$name.report"
}
run notes-early 0 pass generated-notes
run pins-early 0 pass selected-caller
sed 's/TAG: \${{ steps.ver.outputs.tag }}/TAG: v1.0.0/' "$w/release" > "$workflow"
run notes-early 1 fail stale-notes-version
sed 's/TAG: .*/TAG: ver.outputs.tag/' "$w/release" > "$workflow"
run notes-early 1 fail literal-output-reference
sed 's/--version "$TAG"/--version "$TAG" --tag v1.0.0/' "$w/release" > "$workflow"
run notes-early 1 fail duplicate-note-tag
sed 's|RELEASE_NOTES.md"$|RELEASE_NOTES.md" \|\| true|' "$w/release" > "$workflow"
run notes-early 1 fail masked-note-error
sed 's|check-ingredient-pins.sh" .github/workflows/pin-updates.yml|check-ingredient-pins.sh" .github/workflows/absent.yml|' "$w/release" > "$workflow"
run pins-early 1 fail unexamined-pin-caller
sed 's|actions/install@v1|actions/install@development|' "$w/release" > "$workflow"
run pins-early 1 fail unverified-scripts-directory
cp "$w/release" "$workflow"
git -C "$r" rm -qf .github/workflows/pin-updates.yml
run pins-early 0 not-applicable no-pin-caller
printf 'PASS: policy-linux-early\n'
