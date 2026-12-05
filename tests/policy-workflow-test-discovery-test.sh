#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/test-discovery.sh -- observe the discovery invocation rather than workflow mentions or selected tests.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-test-discovery.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/test.yml" <<'YAML'
name: Test with run-repo-tests.sh or ctest
on: pull_request
jobs:
  shell-suites:
    runs-on: ubuntu-latest
    steps:
      # run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
      - run: echo 'sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"'
      - if: ${{ false }}
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
      - working-directory: vendor
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
      - run: sh tests/widget-test.sh
      - run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" || true
      - run: |
          set -eu
          sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" --strict-host
  inactive:
    runs-on: ubuntu-latest
    if: false
    steps:
      - run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
  native:
    runs-on: macos-15
    steps:
      - run: sh scripts/run-repo-tests.sh
      - run: ctest --preset test -R single-test
      - run: ctest --preset test --output-on-failure
YAML
model=$here/scripts/policy/workflow/model.sh
sh "$model" test-discovery --workflow "$w/test.yml" > "$w/report"
sh "$here/scripts/policy/format.sh" validate "$w/report"
awk -F '\t' '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="workflow-test-discovery" && $3=="pass" {
  verdict[$4]=$5; seen++
 }
 END {
  exit !(authority==1 && seen==3 &&
         verdict["shell-suites/5"]=="installed shared runner, strict host discovery" &&
         verdict["native/0"]=="checkout-local shared runner, shell discovery" &&
         verdict["native/2"]=="CTest driver, configured suite discovery")
 }
' "$w/report"
printf 'PASS: policy-workflow-test-discovery\n'
