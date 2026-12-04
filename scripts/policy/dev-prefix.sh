#!/bin/sh
# platform: host-agnostic
# spec: tests/msc-template-test.sh -- resolve scripts with the same consumer discovery template.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$SELF/templates/msc.sh"
printf '%s\n' "$SHIPYARD_SCRIPTS"
