#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/linux-build.md -- selected release artifacts and their inputs inherit the actual producer runners.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-linux-build-placement.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/port
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
cat > "$w/release" <<'YAML'
on: workflow_dispatch
jobs:
  compile:
    runs-on: ubuntu-24.04
    steps:
      - run: shipyard-cmake --build --preset x86_64
      - uses: actions/upload-artifact@v7
        with: {name: stage, path: build/stage.tar}
  assemble:
    needs: compile
    runs-on: ubuntu-latest
    steps:
      - uses: actions/download-artifact@v8
        with: {name: stage, path: inputs}
      - run: sh build/package-pkg.sh
      - uses: actions/upload-artifact@v7
        with: {name: signed, path: dist}
  smoke:
    needs: assemble
    runs-on: macos-26
    steps:
      - uses: actions/download-artifact@v8
        with: {name: signed, path: dist}
      - run: sh tests/smoke.sh
  publish:
    needs: [assemble, smoke]
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with: {artifact: signed}
YAML
cp "$w/release" "$release"

run() {
 expected=$1;verdict=$2;finding=$3;name=$4;status=0
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/workflow/linux-build.sh" --root "$r" --snapshot "$w/snapshot" --out "$w/report" || status=$?
 [ "$status" = "$expected" ] || { echo "FAIL: $name exit $status wanted $expected";cat "$w/report";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v verdict="$verdict" -v finding="$finding" '
  $1=="result" && $2=="linux-build" && $3==verdict && index($5,finding){n++}
  END{exit n!=1}
 ' "$w/report" || { echo "FAIL: $name needs $verdict and $finding";cat "$w/report";exit 1; }
 rm "$w/snapshot" "$w/report"
}
run 0 pass 'stage' linux-slices
sed 's/ubuntu-24\.04/macos-26/' "$w/release" > "$release"
run 1 fail 'stage' mac-slice
printf '\n## Conformance deviations\n- macos-runner:release.yml:compile: The supported SDK needs macOS. Exit: use the Linux cross compiler.\n' >> "$r/INGREDIENTS.md"
run 0 exempt-with-record 'supported SDK' named-blocker
printf 'ingredients\n' > "$r/INGREDIENTS.md"
sed 's/ubuntu-latest/macos-26/' "$w/release" > "$release"
run 1 fail 'signed' mac-packaging
sed 's/name: stage, path: inputs/name: stage, path: inputs, run-id: 111/' "$w/release" > "$release"
run 2 blocked 'same-run' downloaded-other-run
sed 's/needs: compile/needs: smoke/' "$w/release" > "$release"
run 1 fail 'depends on' missing-required-producer
awk '/^        with: .*name: signed,/ {print "        if: false"} {print}' "$w/release" > "$release"
run 1 fail 'cannot supply signed' skipped-upload
sed 's/runs-on: ubuntu-24\.04/runs-on: ${{ inputs.worker }}/' "$w/release" > "$release"
run 2 blocked 'stage' unresolved-runner
printf 'PASS: policy-linux-build-placement\n'
