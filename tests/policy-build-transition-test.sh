#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/build-step-parity.md -- compare an actual declared artifact-producing role across its original macOS-to-Linux history.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-build-transition.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
mkdir -p "$r/.github/workflows"
git -C "$r" init -q
entry=.github/workflows/release.yml
source=$r/$entry
cat > "$w/mac" <<'YAML'
on: push
jobs:
  build:
    runs-on: macos-26
    timeout-minutes: 120
    steps:
      - uses: actions/checkout@v7
      - id: pins
        run: echo "go=$(cat components/golang/version)" >> "$GITHUB_OUTPUT"
      - uses: Mavergreen/shipyard/.github/actions/install@v1
        with:
          products: go127-cross@${{ steps.pins.outputs.go }}
      - name: Record the toolchain
        run: |
          clang --version
          xcodebuild -version
      - name: Build and test
        run: |
          shipyard-cmake --preset cross
          shipyard-cmake --build --preset cross
          shipyard-ctest --preset cross
      - uses: actions/upload-artifact@v7
        with:
          name: gobin
          path: gobin.tar
  package:
    needs: [build]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/download-artifact@v8
        with:
          name: gobin
          path: dist
YAML
cp "$w/mac" "$source"
git -C "$r" add "$entry"
git -C "$r" -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false commit -qm mac
baseline=$(git -C "$r" rev-parse HEAD)
awk '/- name: Record the toolchain/ {for(i=1;i<=3;i++)getline;next} {sub(/macos-26/,"ubuntu-latest");sub(/120/,"60")} /shipyard-ctest/ {sub(/^          /,"      - run: ")} {print}' "$w/mac" > "$w/linux"
cp "$w/linux" "$source"
run() {
 label=$1;wanted=$2;detail=$3;status=0
 git -C "$r" add "$entry"
 sh "$here/scripts/policy/workflow/model.sh" build-step-parity --root "$r" --entry "$entry" --out "$w/$label" \
   --macos-baseline "$baseline" --job build --artifact gobin || status=$?
 [ "$status" = "$wanted" ] && sh "$here/scripts/policy/format.sh" validate "$w/$label" && grep -Fq "$detail" "$w/$label" || {
  printf 'FAIL: %s expected %s and %s, got %s\n' "$label" "$wanted" "$detail" "$status"
  [ ! -f "$w/$label" ] || cat "$w/$label"
  exit 1
 }
}
run unchanged-recipe 0 'same shared build recipe'
sed 's|shipyard-cmake --build --preset cross|shipyard-cmake --build --preset other|' "$w/linux" > "$source"
run preset-drift 1 'same preset'
sed 's/path: dist/path: unrelated/' "$w/linux" > "$source"
run consumer-drift 1 'build steps or artifact consumer changed'
sed 's/go127-cross@/go126-cross@/' "$w/linux" > "$source"
run installer-drift 1 'build steps or artifact consumer changed'
sed 's/needs: \[build\]/needs: [different]/' "$w/linux" > "$source"
run missing-consumer 1 'required artifact consumer'
awk '/runs-on: ubuntu-latest/ && !changed++ {print;print "    defaults: {run: {shell: \"bash {0}\"}}";next} {print}' "$w/linux" > "$source"
run opaque-shell 2 'standard shell failure behavior'
cp "$w/linux" "$source"
tree=$(git -C "$r" rev-parse HEAD^{tree})
baseline=$(printf 'unrelated macOS root\n' | git -C "$r" -c user.name=Fixture -c user.email=fixture@example.invalid commit-tree "$tree")
run unrelated-baseline 2 'first-parent history'
printf 'PASS: policy-build-transition\n'
