#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/no-vendored-shipyard.md -- consume the shared install action instead of carrying a copy of Shipyard.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-no-vendored-shipyard.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
cat > "$w/release" <<'YAML'
on: push
jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - name: Example prose about an old use
        run: echo 'Mavergreen/shipyard/.github/actions/install@0123456789012345678901234567890123456789'
      - uses: Mavergreen/shipyard/.github/actions/install@v1
YAML
cp "$w/release" "$release"
git -C "$r" add .github
run() {
 name=$1;want=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/consumer-discovery.sh" no-vendored-shipyard --root "$r" --snapshot "$w/$name.snapshot" --kind product > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="no-vendored-shipyard" && $3==want {found=1} END{exit !found}' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
run moving-release pass
sed 's/install@v1$/install@v1.2.3/' "$w/release" > "$release"
run versioned-release pass
sed 's/install@v1$/install@0123456789012345678901234567890123456789/' "$w/release" > "$release"
run raw-commit-pin fail
sed 's/install@v1$/install@development/' "$w/release" > "$release"
run development-action fail
cp "$w/release" "$release"
mkdir -p "$r/.github/actions/build"
cat > "$r/.github/actions/build/action.yml" <<'YAML'
name: Build
runs:
  using: composite
  steps:
    - uses: ./vendor/shipyard/.github/actions/install
YAML
git -C "$r" add .github/actions
run vendored-composite-install fail
git -C "$r" rm -qrf .github/actions
mkdir -p "$r/vendor/shipyard"
cp "$here/MavericksShipyardConfig.cmake" "$r/vendor/shipyard/"
git -C "$r" add vendor
run vendored-package-config fail
git -C "$r" rm -qrf vendor
cat > "$r/.gitmodules" <<'MODULE'
[submodule "shared build tooling"]
  path = vendor/shipyard
  url = https://github.com/Mavergreen/shipyard.git
MODULE
git -C "$r" add .gitmodules
run vendored-submodule fail
git -C "$r" rm -qf .gitmodules
cp "$here/MavericksShipyardConfig.cmake" "$r/"
git -C "$r" add MavericksShipyardConfig.cmake
git -C "$r" remote add origin https://github.com/Mavergreen/shipyard.git
run own-source pass
git -C "$r" remote set-url origin https://github.com/Mavergreen/example.git
run copied-root-config fail
printf 'PASS: policy-no-vendored-shipyard\n'
