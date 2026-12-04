#!/bin/sh
# platform: host-agnostic
# spec: check-family-conventions.sh clause 14 gates a repo's wiring at PR time; publish-release.yml
#       itself is the one place EVERY release passes through -- hand-tagged, re-dispatched, or from a
#       repo that never had the PR gate -- so it is the only check a body regression cannot route
#       around.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$here/../.github/workflows/publish-release.yml"

evidence="$(mktemp -d "${TMPDIR:-/tmp}/publish-notes-shape.XXXXXX")"
trap 'rm -rf "$evidence"' EXIT
sh "$here/../scripts/policy/workflow/publisher-retry.sh" --contract release-assets-complete \
  --workflow "$w" --out "$evidence/report"
awk -F '\t' '
 $1=="result" && $2=="release-assets-complete" && $3=="pass" && $4=="versioned-release-body" {n++}
 END{exit n!=1}
' "$evidence/report"

S="$here/../scripts/check-release-notes.sh"
T="$evidence"

printf '## %s\n\nAutomated release.\n' 9.9p2-mavericks.6 > "$T/hand.md"
if sh "$S" "$T/hand.md" 9.9p2-mavericks.6 >/dev/null 2>&1; then
  echo "FAIL: a hand-rolled body from a repo that never adopted the shared generator (no '### What changed') must not pass"; exit 1
fi
echo "ok: a hand-rolled body is refused"

: > "$T/empty.md"
if sh "$S" "$T/empty.md" 9.9p2-mavericks.6 >/dev/null 2>&1; then
  echo "FAIL: an empty body must not pass -- tailscale published one on EVERY release, forever, before this check closed the hole"; exit 1
fi
echo "ok: an empty body is refused"

echo "PASS: publish-notes-shape"
