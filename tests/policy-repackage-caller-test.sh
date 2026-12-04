#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/repackage-caller.sh -- bind the release-moving pin filter to the real reusable workflow call.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-repackage-caller.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/checkout";r=$w/checkout
mkdir -p "$r/.github/workflows" "$r/components/compiler"
printf '6.4\n' > "$r/UPSTREAM_VERSION"
printf '7.3\n' > "$r/components/compiler/version"
cat >> "$r/INGREDIENTS.md" <<'INGREDIENTS'

## Declared state

- upstream: UPSTREAM_VERSION
- compiler: components/compiler/version
INGREDIENTS
cat > "$w/caller" <<'YAML'
on:
  push: {branches: [main], paths: ['components/**', UPSTREAM_VERSION]}
jobs:
  packaging:
    permissions: {actions: write}
    uses: >-
      Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: UPSTREAM_VERSION
YAML
cat > "$w/release" <<'YAML'
on:
  workflow_dispatch:
    inputs:
      local_release:
        type: boolean
        default: false
jobs:
  smoke:
    runs-on: ubuntu-latest
    steps:
      - run: echo 'repackage-on-ingredient-bump.yml'
YAML
default="$r/.github/workflows/repackage-on-ingredient-bump.yml"
alternate="$r/.github/workflows/alternate.yml"
release="$r/.github/workflows/release.yml"
cp "$w/release" "$release"
run() {
 want=$1;name=$2;expected=${3:-pass};status=0
 git -C "$r" add -A
 sh "$here/scripts/policy/workflow/repackage-caller.sh" --root "$r" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || { [ ! -e "$w/$name.report" ] || cat "$w/$name.report";echo "FAIL: $name returned $status expected $want";exit 1; }
 awk -F '\t' -v verdict="$expected" '$1=="result" && $2=="repackage-caller" && $3==verdict {n++} END{exit n!=1}' "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 1 missing-declared-caller fail
cp "$w/caller" "$default"
run 0 conventional
cp "$w/caller" "$alternate"
run 0 conventional-wins
mv "$default" "$alternate"
cp "$w/release" "$default"
run 0 folded-alternate-and-decoy
cp "$w/caller" "$r/.github/workflows/other.yml"
run 1 multiple-alternate-callers fail
rm "$r/.github/workflows/other.yml"
sed 's/branches: \[main\]/branches: [other]/' "$w/caller" > "$alternate"
run 1 wrong-branch fail
sed 's/actions: write/actions: read/' "$w/caller" > "$alternate"
run 1 no-dispatch-authority fail
sed "s/'components\/\*\*'/'components\/**', '.github\/**'/" "$w/caller" > "$alternate"
run 1 watches-ci-only-path fail
sed "s/'components\/\*\*'/'components\/**', '!components\/compiler\/**'/" "$w/caller" > "$alternate"
run 1 missing-declared-pin fail
sed '/own-upstream-paths:/d' "$w/caller" > "$alternate"
run 1 still-classifies-upstream-as-ingredient fail
cp "$w/caller" "$alternate"
sed 's/type: boolean/type: string/' "$w/release" > "$release"
run 1 invalid-release-input fail
rm "$alternate"
sed '/^- compiler:/d' "$r/INGREDIENTS.md" > "$w/upstream-only"
cp "$w/upstream-only" "$r/INGREDIENTS.md"
run 0 upstream-only not-applicable
printf 'PASS: policy-repackage-caller\n'
