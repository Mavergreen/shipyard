#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/product-commands.sh -- native command position and runner identity decide launcher adoption.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-launcher-only.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows" "$r/build" "$r/tests"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: workflow_dispatch
jobs:
  linux:
    runs-on: ubuntu-latest
    steps:
      - run: cmake --build scratch
  windows:
    runs-on: windows-latest
    steps:
      - shell: bash
        run: ctest
  darwin:
    runs-on: macos-latest
    steps:
      - name: unrelated cmake prose
        run: |
          command -v cmake
          echo 'example; cpack'
          cat <<'EXAMPLE'
          cmake --build scratch
          EXAMPLE
          shipyard-cmake --build scratch
YAML
cat > "$r/build/source with spaces.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
echo '(cmake --build scratch)'
case "$1" in
  cmake) shift; shipyard-cmake "$@" ;;
  (ctest|cpack) shipyard-ctest ;;
  esac-example)
    case "$2" in cpack) shipyard-cpack ;; esac ;;
esac
case in in
  ctest) shipyard-ctest ;;
esac
shipyard-ctest
SCRIPT
printf 'cmake --build in-test\n' > "$r/tests/fixture.sh"
run() {
 want=$1;expected=$2;subject=$3;shift 3
 git -C "$r" add -A
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != "$want" ] || ! awk -F '\t' -v want="$expected" -v path="$subject" '
  $1=="result" && $2=="launcher-only" && $3==want && $4==path {n++}
  END{exit n!=1}
 ' "$w/report";then
  awk -F '\t' '$1=="result" && ($2=="launcher-only" || $3~/^(blocked|fail)$/)' "$w/report"
  cat "$w/error";printf 'FAIL: expected %s for %s with status %s, got %s\n' "$expected" "$subject" "$want" "$rc";exit 1
 fi
}
run 0 pass .
printf '          (env CHECK=1 /usr/bin/cmake --build scratch) # actual call\n' >> "$r/.github/workflows/ci.yml"
run 1 fail .github/workflows/ci.yml
printf '\n## Conformance deviations\n\n- shipyard-cmake-only:.github/workflows/ci.yml: test the system cmake during transition; remove after adopting the paired launcher.\n' >> "$r/INGREDIENTS.md"
run 0 exempt-with-record .github/workflows/ci.yml
printf 'case "$1" in cmake) env CHECK=1 /usr/local/bin/cpack ;; esac\n' >> "$r/build/source with spaces.sh"
run 1 fail 'build/source with spaces.sh'
run 0 not-applicable . --kind non-product
printf 'printf "PASS: launcher fixture shell\n"\n' > "$r/build/source with spaces.sh"
cat > "$r/.github/workflows/unknown.yml" <<'YAML'
on: workflow_dispatch
jobs:
  choose:
    runs-on: ${{ matrix.host }}
    steps:
      - run: xcrun --sdk macosx ctest
YAML
run 1 fail .github/workflows/unknown.yml
printf 'PASS: policy-launcher-only\n'
