#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/consumer-no-prefix-override.md -- use the installed package discovery route in authored consumer builds.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-consumer-prefix.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows" "$r/build"
workflow=$r/.github/workflows/release.yml
project=$r/CMakeLists.txt
cat > "$w/workflow" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: shipyard-cmake --preset x86_64
      - run: echo 'shipyard-cmake -DCMAKE_PREFIX_PATH=/old/example'
      - run: |
          CMAKE_PREFIX_PATH=/old/example
          printf '%s\n' "$CMAKE_PREFIX_PATH"
YAML
cat > "$w/project" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(Widget NONE)
# spec: tests/policy-consumer-prefix-test.sh -- prose and comments name an old override without applying it.
message(STATUS "The older example used set(CMAKE_PREFIX_PATH /example)")
find_package(MavericksShipyard REQUIRED)
list(LENGTH CMAKE_PREFIX_PATH before)
CMAKE
cp "$w/workflow" "$workflow"
cp "$w/project" "$project"
git -C "$r" add .github CMakeLists.txt
run() {
 name=$1;want=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/consumer-discovery.sh" consumer-no-prefix-override --root "$r" --snapshot "$w/$name.snapshot" --kind product > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="consumer-no-prefix-override" && $3==want {found=1} END{exit !found}' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
run ordinary-discovery pass
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/public" || status=$?
[ "$status" -le 2 ]
sh "$here/scripts/policy/format.sh" validate "$w/public"
awk -F '\t' '$1=="result" && $2=="consumer-no-prefix-override" && $3=="pass" {found=1} END{exit !found}' "$w/public" || { cat "$w/public";exit 1; }
CMAKE_PREFIX_PATH=/tmp/developer-prefix run local-launcher-override pass
sed 's/--preset x86_64/--preset x86_64 -DCMAKE_PREFIX_PATH=\/private\/prefix/' "$w/workflow" > "$workflow"
run configure-prefix fail
sed 's|--preset x86_64|--preset x86_64 -D "CMAKE_PREFIX_PATH:PATH=/private/prefix"|' "$w/workflow" > "$workflow"
run quoted-configure-prefix fail
sed 's|--preset x86_64|--preset x86_64 -DCMAKE_PREFIX_PATH=""|' "$w/workflow" > "$workflow"
run explicit-empty-prefix fail
awk '{if($0=="    steps:")print "    env: {CMAKE_PREFIX_PATH: \047\047}";print}' "$w/workflow" > "$workflow"
run empty-workflow-prefix fail
cat > "$w/case-workflow" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: |
          case "$TOOL" in
            shipyard-cmake) echo '-DCMAKE_PREFIX_PATH=/old/example' ;;
            *) shipyard-cmake --preset x86_64 ;;
          esac
YAML
cp "$w/case-workflow" "$workflow"
run tool-in-case-label pass
sed 's|x86_64 ;;|x86_64 -D "CMAKE_PREFIX_PATH=/private/prefix" ;;|' "$w/case-workflow" > "$workflow"
run actual-configure-in-case-branch fail
cp "$w/workflow" "$workflow"
printf '%s\n' '      - run: export CMAKE_PREFIX_PATH=/private/prefix' >> "$workflow"
run exported-workflow-prefix fail
awk '{if($0=="    steps:")print "    env: {MavericksShipyard_DIR: /private/module}";print}' "$w/workflow" > "$workflow"
run workflow-prefix fail
cp "$w/workflow" "$workflow"
printf 'set(CMAKE_PREFIX_PATH "/private/prefix")\n' >> "$project"
run cmake-prefix fail
cp "$w/project" "$project"
printf 'set(CMAKE_PREFIX_PATH "")\n' >> "$project"
run empty-cmake-prefix fail
sed '/find_package(MavericksShipyard/ s/.*/include(Mavericks)/' "$w/project" > "$project"
run manually-included-module fail
cp "$w/project" "$project"
printf '%s\n' '{"version": 6, "configurePresets": [{"name": "x86_64", "cacheVariables": {"CMAKE_PREFIX_PATH": "/private/prefix"}}]}' > "$r/CMakePresets.json"
git -C "$r" add CMakePresets.json
run preset-prefix fail
git -C "$r" rm -qf CMakePresets.json
printf '%s\n' '      - run: shipyard-cmake --install build --prefix "/usr/local/mavergreen/shipyard"' >> "$workflow"
run manual-shipyard-install fail
cp "$w/workflow" "$workflow"
printf '%s\n' '      - run: env DESTDIR="$stage" shipyard-cmake --install build --prefix "/usr/local/mavergreen/shipyard"' >> "$workflow"
run staged-manual-shipyard-install fail
sed 's|/usr/local/mavergreen/shipyard|/usr/local/mavergreen/widget|' "$workflow" > "$w/stage-product"
cp "$w/stage-product" "$workflow"
run ordinary-product-staging pass
git -C "$r" remote add origin https://github.com/Mavergreen/shipyard.git
run shipyard-own-development not-applicable
printf 'PASS: policy-consumer-prefix\n'
