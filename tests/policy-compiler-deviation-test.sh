#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/product-commands.sh -- explicit system Clang use requires the same source and ingredient decision.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-compiler-deviation.XXXXXX"); trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
r=$w/product
mkdir "$r/build"
printf '%s\n' 'cmake_minimum_required(VERSION 3.25)' 'message("example: use /usr/bin/clang")' > "$r/CMakeLists.txt"
run() {
  expectation=$1; subject=$2
  git -C "$r" add -A
  rm -f "$w/input"
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/input"
  sh "$here/scripts/policy/rules/product-commands.sh" compiler-deviation --root "$r" --snapshot "$w/input" --kind product > "$w/report"
  awk -F '\t' -v expected="$expectation" -v path="$subject" '
    $1=="result" && $2=="compiler-deviation" && $3==expected && $4==path {n++}
    END {exit n!=1}
  ' "$w/report" || { cat "$w/report"; exit 1; }
}
run pass .
cat > "$r/build/select.sh" <<'SHELL'
#!/bin/sh
# platform: host-agnostic
CC="$(xcrun -f clang)"
export CC
SHELL
run fail build/select.sh
printf '\n## Conformance deviations\n\n- apple-clang:build/select.sh: arm64 host tool needs a C++ runtime; exit: clang22 provides the runtime\n' >> "$r/INGREDIENTS.md"
run fail build/select.sh
grep -qF 'cite the scoped deviation' "$w/report"
printf '%s\n' '# spec: INGREDIENTS.md apple-clang:build/select.sh -- arm64 host C++ runtime until clang22 supplies it.' >> "$r/build/select.sh"
run exempt-with-record build/select.sh
printf '%s\n' 'include(RequireAppleClang)' >> "$r/CMakeLists.txt"
run fail CMakeLists.txt
grep -qF 'RequireAppleClang' "$w/report"
printf '%s\n' '#!/bin/sh' '# platform: host-agnostic' \
  'shipyard-cmake -D "CMAKE_C_COMPILER:FILEPATH=/usr/bin/clang" -S . -B /tmp/build' > "$r/build/configure.sh"
run fail build/configure.sh
grep -qF '/usr/bin/clang' "$w/report"
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/check.yml" <<'YAML'
name: Check
on: [push]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: /usr/bin/clang++ --version
YAML
run fail .github/workflows/check.yml
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/public" || status=$?
[ "$status" = 1 ]
sh "$here/scripts/policy/format.sh" validate "$w/public"
awk -F '\t' '
  $1=="result" && $2=="compiler-deviation" && $3=="fail" && $4==".github/workflows/check.yml" {found++}
  END {exit found!=1}
' "$w/public"
printf 'PASS: policy-compiler-deviation\n'
