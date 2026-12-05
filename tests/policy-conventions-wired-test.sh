#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/conventions-wired.md -- a required pull-request job invokes the shared conventions gate for the candidate checkout.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-conventions-wired.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
git -C "$r" remote add origin https://github.com/Mavergreen/openssh.git
mkdir -p "$r/.github/workflows"
release=$r/.github/workflows/release.yml
workflow=$r/.github/workflows/ci.yml
cat > "$release" <<'YAML'
name: Release
on: workflow_dispatch
jobs:
  demo:
    runs-on: ubuntu-latest
    steps:
      - run: true
YAML
cat > "$w/good" <<'YAML'
name: CI
on:
  pull_request:
    branches: [main]
jobs:
  conventions:
    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
YAML
cp "$w/good" "$workflow"
git -C "$r" add .github
run() {
 rm -f "$w/source"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
 sh "$here/scripts/policy/rules/conventions-wired.sh" conventions-wired --root "$r" --snapshot "$w/source" --kind product > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$1" '$1=="result" && $2=="conventions-wired" {n++;actual=$3} END{exit !(n==1 && actual==want)}' "$w/report" || {
  printf 'FAIL: conventions-wired expected %s\n' "$1" >&2;cat "$w/report" >&2;exit 1;
 }
}
run pass
sed 's/pull_request:/push:/' "$w/good" > "$workflow"
run fail
sed 's/branches: \[main\]/paths: [CMakeLists.txt]/' "$w/good" > "$workflow"
run blocked
awk '{print} /  conventions:$/ {print "    if: false"}' "$w/good" > "$workflow"
run fail
awk '{print} /  conventions:$/ {print "    name: uses Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1"}' "$w/good" | sed 's|uses: Mavergreen/shipyard|uses: Other/shipyard|' > "$workflow"
run fail
awk '{print} /  conventions:$/ {print "    needs: skip"}' "$w/good" > "$workflow"
run blocked
awk '{print} /@v1$/ {print "    with: { shipyard-ref: topic }"}' "$w/good" > "$workflow"
run fail
# spec: scripts/policy/explain/conventions-wired.md -- the Shipyard route binds the same-source workflow and required step.
git -C "$r" remote remove origin
cp "$here/.github/workflows/linux-host.yml" "$r/.github/workflows/linux-host.yml"
touch "$r/MavericksShipyardConfig.cmake"
sed 's|Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1|./.github/workflows/linux-host.yml|' "$w/good" > "$workflow"
git -C "$r" add .github MavericksShipyardConfig.cmake
run pass
sed 's|sh scripts/check-family-conventions.sh|echo scripts/check-family-conventions.sh|' "$here/.github/workflows/linux-host.yml" > "$r/.github/workflows/linux-host.yml"
run fail
cp "$here/.github/workflows/family-conventions.yml" "$r/.github/workflows/family-conventions.yml"
sed 's|Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1|./.github/workflows/family-conventions.yml|' "$w/good" > "$workflow"
git -C "$r" add .github
run pass
sed 's|path: .shipyard|path: other|' "$here/.github/workflows/family-conventions.yml" > "$r/.github/workflows/family-conventions.yml"
run fail
printf 'PASS: policy-conventions-wired\n'
