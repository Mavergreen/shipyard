#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/product-commands.sh -- actual native packaging commands need a recorded scoped or grandfathered reason.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-packager-source.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows" "$r/build" "$r/test" "$r/tests"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: workflow_dispatch
jobs:
  compile:
    runs-on: macos-latest
    steps:
      - name: pkgbuild is a tempting shortcut
        run: |
          echo 'instead of productbuild use the shared packager'
          command -v pkgbuild
YAML
cat > "$r/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.15)
project(packager LANGUAGES NONE)
message("example: COMMAND /usr/bin/pkgbuild")
#[=[
execute_process(COMMAND /usr/bin/pkgbuild)
]=]
add_custom_target(packager COMMAND "${CMAKE_COMMAND}" -E echo productbuild)
CMAKE
printf 'pkgbuild --version\n' > "$r/test/throwaway.sh"
printf 'productbuild --version\n' > "$r/tests/throwaway.sh"
run() {
 want=$1;expected=$2;subject=$3
 git -C "$r" add -A
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != "$want" ] || ! awk -F '\t' -v want="$expected" -v path="$subject" '
  $1=="result" && $2=="packager-shared" && $3==want && $4==path {n++}
  END{exit n!=1}
 ' "$w/report";then
  awk -F '\t' '$1=="result" && ($2=="packager-shared" || $3~/^(blocked|fail)$/)' "$w/report"
  cat "$w/error";printf 'FAIL: expected %s for %s with status %s, got %s\n' "$expected" "$subject" "$want" "$rc";exit 1
 fi
}
cat > "$r/build/classify.sh" <<'SHELL'
#!/bin/sh
# platform: host-agnostic
case "$1" in
  pkgbuild|productbuild) printf '%s\n' "native packager" ;;
esac
SHELL
run 0 pass .
printf '%s\n' '#!/bin/sh' '# platform: host-agnostic' 'case "$1" in' \
  '  build) pkgbuild --version ;;' 'esac' > "$r/build/classify.sh"
run 1 fail build/classify.sh
rm "$r/build/classify.sh"
printf 'execute_process(\n  COMMAND "/usr/bin/pkgbuild" --version)\n' >> "$r/CMakeLists.txt"
run 1 fail CMakeLists.txt
printf '\n## Conformance deviations\n\n- packager:CMakeLists.txt: compare against the legacy pkg sealed by macOS; remove after the portable packager fixtures agree.\n' >> "$r/INGREDIENTS.md"
run 0 exempt-with-record CMakeLists.txt
printf '          (env PKG=1 /usr/bin/productbuild --version) # actual call\n' >> "$r/.github/workflows/ci.yml"
mkdir -p "$r/.github/actions/package"
cat > "$r/.github/actions/package/action.yml" <<'YAML'
name: Package
runs:
  using: composite
  steps:
    - shell: sh
      run: /usr/bin/pkgbuild --version
YAML
run 1 fail .github/workflows/ci.yml
awk -F '\t' '$1=="result" && $2=="packager-shared" && $3=="fail" && $4==".github/actions/package/action.yml" {n++} END{exit n!=1}' "$w/report"
git -C "$r" rm -qf .github/actions/package/action.yml
printf '          echo done\n' > "$w/tail"
sed '$d' "$r/.github/workflows/ci.yml" > "$w/workflow"
cat "$w/workflow" "$w/tail" > "$r/.github/workflows/ci.yml"
cat > "$r/build/package-pkg.sh" <<'SHELL'
#!/bin/sh
# platform: host-agnostic
if [ "$(uname -s)" = Darwin ];then
  # platform: guarded macOS-only call -- uname limits this legacy packager fixture to Darwin.
  pkgbuild --version
fi
SHELL
run 1 fail build/package-pkg.sh
git -C "$r" remote add origin https://github.com/Mavergreen/openssh.git
GITHUB_REPOSITORY=Mavergreen/openssh run 0 exempt-with-record build/package-pkg.sh
printf 'PASS: policy-packager-shared\n'
