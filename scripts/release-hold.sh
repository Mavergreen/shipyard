#!/bin/sh
# platform: host-agnostic
#   usage: release-hold.sh [--root DIR]
#          Is this product's release held? A hold is a "- hold: <reason; until ...>" line in INGREDIENTS.md's
#          "## Conformance deviations" (read by deviations.sh, the one parser of that section). Held: prints the
#          reason and exits 0. Not held: exits 1 silently. Exit 2 on a usage error or an unreadable section.
#          release-decision.sh and reconcile.yml consult it, so no automatic path publishes a held product;
#          only a person's local_release dispatch overrides it, and lifting it is a commit.
#          (jdk-25 25.0.5.1-mavericks.2: a held build the nightly reconcile dispatch published anyway.)
# spec: tests/release-decision-test.sh "hold"
set -eu
ROOT=.
case "${1:-}" in
  --root) [ $# -ge 2 ] || { echo "usage: release-hold.sh [--root DIR]" >&2; exit 2; }; ROOT="$2" ;;
  '') : ;;
  *) echo "usage: release-hold.sh [--root DIR]" >&2; exit 2 ;;
esac
devs="$(sh "$(cd "$(dirname "$0")" && pwd)/deviations.sh" "$ROOT")" || exit 2
reason="$(printf '%s\n' "$devs" | awk '$1 == "hold" { sub(/^[^ ]+ [^ ]+ /, ""); print; exit }')"
[ -n "$reason" ] || exit 1
printf '%s\n' "$reason"
