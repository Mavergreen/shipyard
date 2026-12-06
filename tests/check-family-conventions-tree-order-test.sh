#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-family-conventions.sh -- a direct root-bound tree record and assertion must surround the build.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$here/lib/conventions_fixture.sh"
check_case() {
  variant=$1
  expected=$2
  location=$work/$variant
  mkrepo "$location"
  receiver=$location/.github/workflows/tree.yml
  cat > "$receiver" <<'YML'
name: Direct build order
on:
  push:
    branches: [main]
jobs:
  local-build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: Mavergreen/shipyard/.github/actions/install@v1
YML
  case "$variant" in
    ordered|syntax-only)
      release=$location/.github/workflows/release.yml
      sed '/assert-tree-clean[.]sh/d' "$release" > "$work/release"
      mv "$work/release" "$release"
      git -C "$location" add .github/workflows/release.yml
      ;;
  esac
  case "$variant" in
    ordered)
      cat >> "$receiver" <<'YML'
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
      - run: shipyard-cmake --build out
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"
YML
      ;;
    syntax-only)
      cat >> "$receiver" <<'YML'
      - run: sh -n "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
      - run: shipyard-cmake --build out
      - run: sh -en "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"
YML
      ;;
    reversed)
      cat >> "$receiver" <<'YML'
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"
      - run: shipyard-cmake --build out
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
YML
      ;;
    conditional)
      cat >> "$receiver" <<'YML'
      - if: github.event_name == 'push'
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"
      - run: shipyard-cmake --build out
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
YML
      ;;
    custom-root)
      cat >> "$receiver" <<'YML'
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"
        working-directory: other
      - run: shipyard-cmake --build out
      - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
YML
      ;;
  esac
  git -C "$location" add .github/workflows/tree.yml
  code=0
  (cd "$location" && sh "$S") > "$work/$variant.log" 2>&1 || code=$?
  if [ "$code" != "$expected" ];then
    printf 'FAIL: Check 19 %s exit %s, expected %s\n' "$variant" "$code" "$expected"
    cat "$work/$variant.log"
    return 1
  fi
  case "$variant" in
    reversed)
      grep -Fq 'tree record and assertion are out of order' "$work/$variant.log"
      grep -Fq '.github/workflows/tree.yml' "$work/$variant.log"
      ;;
    syntax-only)
      grep -Fq 'no workflow records the source tree before the build' "$work/$variant.log"
      grep -Fq 'no workflow asserts that the build wrote nothing into the source tree' "$work/$variant.log"
      ;;
  esac
  printf 'PASS: ordinary Check 19 %s\n' "$variant"
}
check_case ordered 0
check_case reversed 1
check_case conditional 0
check_case custom-root 0
check_case syntax-only 1
