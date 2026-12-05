#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/toolchain-pinned.md -- prove shared toolchain operands originate in tracked release pin files with Renovate coverage.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-toolchain-pins.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir -p "$r/.github/workflows" "$r/components/clang22" "$r/components/recaulk" "$r/components/rust"
git -C "$r" init -q
for pin in clang22 recaulk rust;do printf '1.2.3-mavericks.3\n' > "$r/components/$pin/version";done
cat > "$r/.github/renovate.json" <<'JSON'
{
  "extends": ["github>Mavergreen/shipyard"],
  "customManagers": [
    {
      "customType": "regex",
      "managerFilePatterns": ["/^components/clang22/version$/"],
      "matchStrings": ["^(?<currentValue>\\S+)\\s*$"],
      "depNameTemplate": "Mavergreen/clang-22",
      "datasourceTemplate": "github-releases"
    },
    {
      "customType": "regex",
      "managerFilePatterns": ["/^components/rust/version$/"],
      "matchStrings": ["^(?<currentValue>[^\\s]+)\\s*$"],
      "depNameTemplate": "Mavergreen/rust",
      "datasourceTemplate": "github-releases"
    }
  ]
}
JSON
config=$r/.github/renovate.json
cp "$config" "$w/config"
source=.github/workflows/release.yml
workflow=$r/$source
cat > "$w/workflow" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - id: pins
        run: |
          set -eu
          { echo "clang22=$(tr -d '[:space:]' < components/clang22/version)"
            echo "recaulk=$(tr -d '[:space:]' < components/recaulk/version)"; } >> "$GITHUB_OUTPUT"
      - uses: Mavergreen/shipyard/.github/actions/install@v1
        with:
          products: clang22@${{ steps.pins.outputs.clang22 }} recaulk@${{ steps.pins.outputs.recaulk }}
      - run: CL="$(sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" components/clang22)"
      - run: |
          set -eu
          pin() { tr -d '[:space:]' < "components/$1/version"; }
          sh "$SHIPYARD_SCRIPTS/install-products.sh" "rust@$(pin rust)"
YAML
cp "$w/workflow" "$workflow"
evaluate() {
 label=$1;expected=$2;detail=$3
 git -C "$r" add -A
 status=0
 sh "$here/scripts/policy/workflow/model.sh" toolchain-pins --root "$r" --entry "$source" --out "$w/$label" || status=$?
 [ "$status" = "$expected" ] && sh "$here/scripts/policy/format.sh" validate "$w/$label" && grep -Fq "$detail" "$w/$label" || {
  printf 'FAIL: %s expected %s and %s, got %s\n' "$label" "$expected" "$detail" "$status"
  [ ! -f "$w/$label" ] || cat "$w/$label"
  exit 1
 }
}
evaluate canonical 0 'components/recaulk/version'
sed 's/clang22@${{ steps.pins.outputs.clang22 }}/clang22@1.2.3/' "$w/workflow" > "$workflow"
evaluate inline-release 1 'literal'
sed 's/< components\/clang22\/version/< components\/recaulk\/version/' "$w/workflow" > "$workflow"
evaluate unrelated-pin 1 'components/clang22/version'
sed 's|"rust@$(pin rust)"|"rust@$(pin clang22)"|' "$w/workflow" > "$workflow"
evaluate unrelated-shell-pin 1 'components/rust/version'
sed 's|fetch_clang22.sh" components/clang22|fetch_clang22.sh" "$CLANG_PIN"|' "$w/workflow" > "$workflow"
evaluate opaque-fetch 2 'compiler pin directory'
awk '/pin[(][)] [{]/ {print "          SHIPYARD_SCRIPTS=/other/tooling"} {print}' "$w/workflow" > "$workflow"
evaluate foreign-shell-installer 2 'same-checkout toolchain pin reader'
cp "$w/workflow" "$workflow"
sed 's|Mavergreen/clang-22|Mavergreen/future-clang|' "$w/config" > "$config"
evaluate wrong-manager 1 'github-releases'
sed 's|Mavergreen/clang-22|Mavergreen/recaulk|;s|components/clang22/version|components/recaulk/version|' "$w/config" > "$config"
evaluate duplicate-preset 1 'shared preset'
cp "$w/config" "$config"
rm "$r/components/clang22/version"
evaluate absent-pin 1 'tracked pin'
printf 'PASS: policy-toolchain-pins\n'
