#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-observation.sh scripts/policy/equivalence-observation.sh -- unsigned analyses retain complete native subjects, all pairs, failure replay and phase isolation.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
SHIPYARD_TEST_ANALYSIS_PHASE=before-sign sh "$here/tests/policy-compatibility-artifact-test.sh"
SHIPYARD_TEST_ANALYSIS_PHASE=before-sign sh "$here/tests/policy-compatibility-packed-test.sh"
SHIPYARD_TEST_ANALYSIS_PHASE=before-sign sh "$here/tests/policy-equivalence-artifact-test.sh"
printf 'PASS: policy-analysis-before-sign\n'
