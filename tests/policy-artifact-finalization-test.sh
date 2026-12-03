#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/release-final-observation.sh -- final release measurements require unchanged selected bytes and complete native final conformance, not unsigned receipt substitution.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
SHIPYARD_TEST_FINALIZATION=true sh "$here/tests/policy-artifact-before-sign-test.sh"
printf 'PASS: policy-artifact-finalization\n'
