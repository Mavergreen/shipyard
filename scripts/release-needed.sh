#!/bin/sh
# platform: host-agnostic
# usage: release-needed.sh --digest v1:sha256:<hex> --version FULL [--repo OWNER/NAME]
# spec: scripts/policy/registry.tsv -- release decisions share the registered exact state-marker evaluator.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/release-needed.sh" "$@"
