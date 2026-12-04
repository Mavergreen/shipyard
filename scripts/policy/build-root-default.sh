#!/bin/sh
# platform: host-agnostic
# spec: tests/shipyard-launcher-test.sh -- source the same default for launchers and universal builds.
[ -n "${TMPDIR:-}" ] || TMPDIR=/tmp
[ -n "${MAVERICKS_BUILD_ROOT:-}" ] || MAVERICKS_BUILD_ROOT="${TMPDIR%/}/mm-build"
export TMPDIR MAVERICKS_BUILD_ROOT
