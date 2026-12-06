#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/shared-helper-only.md -- preserve Shipyard's protected helper definitions and executable ownership.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-shared-helper-only.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir -p "$r/build" "$r/.github/workflows"
git -C "$r" init -q
git -C "$r" remote add origin https://github.com/Mavergreen/widget
cat > "$r/CMakeLists.txt" <<'CMAKE'
project(widget)
find_package(MavericksShipyard CONFIG REQUIRED)
mavericks_assert_binary_compatible(widget)
CMAKE
cat > "$r/build/tools.sh" <<'SH'
#!/bin/sh
set -eu
shipyard_curl https://example.invalid/source.tar.gz "$1"
SH
cp "$r/CMakeLists.txt" "$w/cmake"
cp "$r/build/tools.sh" "$w/shell"
run() {
 name=$1;want=$2;detail=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/shared-helper-only.sh" shared-helper-only --root "$r" --kind product --snapshot "$w/$name.snapshot" > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" -v detail="$detail" '
  $1=="result" && $2=="shared-helper-only" && $3==want && index($5,detail) {matches++}
  END{exit matches!=1}
 ' "$w/$name.report" || { cat "$w/$name.report";printf 'FAIL: %s expected %s for %s\n' "$name" "$want" "$detail";exit 1; }
}
run uses-provider pass 'protected shared helper'
printf '\n#[=[ function(mavericks_add_updater_app) ]=]\n' >> "$r/CMakeLists.txt"
printf '\n# shipyard_curl() { echo a comment; }\n' >> "$r/build/tools.sh"
run inert-text pass 'protected shared helper'
printf '\nFUNCTION(\n  Mavericks_Add_Updater_App\n)\nendfunction()\n' >> "$r/CMakeLists.txt"
run shadowed-module fail 'mavericks_add_updater_app'
cp "$w/cmake" "$r/CMakeLists.txt"
printf '\nshipyard_curl() { echo replacement; }\n' >> "$r/build/tools.sh"
run shadowed-shell fail 'shipyard_curl'
cp "$w/shell" "$r/build/tools.sh"
printf '\nshipyard_fetch_pinned() { echo unchecked; }\n' >> "$r/build/tools.sh"
run shadowed-pinned-fetch fail 'shipyard_fetch_pinned'
cp "$w/shell" "$r/build/tools.sh"
printf '\nshipyard_fetch_verified() { echo unchecked; }\n' >> "$r/build/tools.sh"
run shadowed-verified-fetch fail 'shipyard_fetch_verified'
cp "$w/shell" "$r/build/tools.sh"
cat > "$r/.github/workflows/release.yml" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: shipyard_curl() { echo replacement; }
YAML
run shadowed-workflow fail 'shipyard_curl'
rm "$r/.github/workflows/release.yml"
cp "$here/scripts/clone_pinned.sh" "$r/build/clone_pinned.sh"
run copied-clone fail 'clone_pinned.sh'
rm "$r/build/clone_pinned.sh"
git -C "$r" remote set-url origin https://github.com/Mavergreen/shipyard
mkdir "$r/scripts"
cp "$here/MavericksMode.cmake" "$r/"
cp "$here/scripts/mavericks_fetch.sh" "$r/scripts/"
run provider pass 'protected shared helper'
cp "$here/MavericksMode.cmake" "$r/build/copied.cmake"
run provider-copy fail 'mavericks_build_mode'
rm "$r/build/copied.cmake" "$r/MavericksMode.cmake" "$r/scripts/mavericks_fetch.sh"
git -C "$r" remote set-url origin https://github.com/Mavergreen/mavericks-vm
mkdir "$r/scripts/vendor"
# spec: Shipyard 56b3fbf1 and Mavergreen/mavericks-vm d43f5d5a -- reproduce the authentic shared bootstrap bytes and its two source records.
git -C "$here" show 56b3fbf1b28ccd8fd4235560fcaad3715e12b70b:scripts/mavericks_fetch.sh > "$r/scripts/vendor/mavericks_fetch.sh"
printf 'Source: https://github.com/Mavergreen/shipyard/blob/v1.0.997/scripts/mavericks_fetch.sh\n' > "$r/scripts/vendor/README.md"
printf 'Pre-install bootstrap uses `scripts/vendor/mavericks_fetch.sh`.\n' > "$r/INGREDIENTS.md"
run exact-bootstrap exempt-with-record 'documented VM bootstrap'
printf '\nexit 0\n' >> "$r/scripts/vendor/mavericks_fetch.sh"
run modified-bootstrap fail 'protected shared helper mavericks_fetch.sh'
printf 'PASS: policy-shared-helper-only\n'
