#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/repackage-decision.sh"

out="$(CHANGED='UPSTREAM_VERSION' OWN_UPSTREAM_PATHS='UPSTREAM_VERSION' sh "$S")"
[ "$out" = "SKIP=own-upstream-changed" ] || { echo "FAIL: own-upstream changed is the N=1 auto-cut path's job, should skip the repackage dispatch: $out"; exit 1; }

out="$(CHANGED="$(printf 'components/golang/version\ncomponents/tailscale/version')" OWN_UPSTREAM_PATHS='components/tailscale/version' sh "$S")"
[ "$out" = "SKIP=own-upstream-changed" ] || { echo "FAIL own-upstream-multi: $out"; exit 1; }

out="$(CHANGED='components/golang/version' OWN_UPSTREAM_PATHS='components/tailscale/version' sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL ingredient/dispatch: $out"; exit 1; }

out="$(CHANGED='components/golang/version' OWN_UPSTREAM_PATHS='' sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL: an ingredient change with empty own-upstream (e.g. container-tools) should dispatch: $out"; exit 1; }

# spec: SKILL.md "Versioning" -- own-upstream declared as a KEY inside a shared file
#       (pins.env:SWIFT_VERSION) is for a repo that keeps every pin in ONE shell file, where
#       path-level ownership cannot tell the upstream pin from an ingredient pin.
work="$(mktemp -d "${TMPDIR:-/tmp}/repackage-decision-t.XXXXXX")"; trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q . && git config user.email t@t && git config user.name t
cat > pins.env <<'EOF'
SWIFT_VERSION="6.3.3"
LLVM_SHA="aaaa"
EOF
git add -A && git commit -qm one
BASE="$(git rev-parse HEAD)"

sed -i.bak 's/LLVM_SHA="aaaa"/LLVM_SHA="bbbb"/' pins.env && rm -f pins.env.bak
git add -A && git commit -qm two
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='pins.env:SWIFT_VERSION' BEFORE="$BASE" sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL: the ingredient key moved, the upstream key did not -- key-level ingredient should dispatch: $out"; exit 1; }

BASE2="$(git rev-parse HEAD)"
sed -i.bak 's/SWIFT_VERSION="6.3.3"/SWIFT_VERSION="6.4.0"/' pins.env && rm -f pins.env.bak
git add -A && git commit -qm three
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='pins.env:SWIFT_VERSION' BEFORE="$BASE2" sh "$S")"
[ "$out" = "SKIP=own-upstream-changed" ] || { echo "FAIL: the upstream key itself moved, so the repo's own new-upstream path owns it -- key-level upstream should skip: $out"; exit 1; }

out="$(CHANGED='components/x/version' OWN_UPSTREAM_PATHS='pins.env:SWIFT_VERSION' BEFORE="$BASE2" sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL: a key entry whose FILE did not change at all should dispatch without consulting git: $out"; exit 1; }

if out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='pins.env:SWIFT_VERSION' sh "$S" 2>&1)"; then
  echo "FAIL: a key entry with no BEFORE cannot answer the question and must fail loudly -- guessing DISPATCH would double-publish an upstream bump, and guessing SKIP would silently stop every repackage; got: $out"; exit 1
fi
printf '%s\n' "$out" | grep -qi 'BEFORE' || { echo "FAIL should name BEFORE: $out"; exit 1; }

# spec: scripts/repackage-decision.sh -- with PUSH_PUBLISHES_FIRST_RELEASE=true, a port whose current
#       upstream has no -mavericks tag yet is the push's own N=1 (release.yml's auto mode); a dispatched local repackage would race it for the same
#       tag, as swift#34 did on 2026-12-21: two release runs, both for 6.4.3-mavericks.1.
up="$work/up"; mkdir "$up"; cd "$up"
git init -q . && git config user.email t@t && git config user.name t
printf '# x\n\n## Versioning\n\n- port\n' > INGREDIENTS.md; printf '1.2\n' > UPSTREAM_VERSION
printf 'CLANG22_VERSION="22.1.8-mavericks.46"\n' > pins.env
git add -A && git commit -qm one
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='UPSTREAM_VERSION' sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL: without PUSH_PUBLISHES_FIRST_RELEASE an untagged upstream still dispatches, for a repo whose push never publishes: $out"; exit 1; }
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='UPSTREAM_VERSION' PUSH_PUBLISHES_FIRST_RELEASE=false sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL: PUSH_PUBLISHES_FIRST_RELEASE=false dispatches: $out"; exit 1; }
if out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='UPSTREAM_VERSION' PUSH_PUBLISHES_FIRST_RELEASE=yes sh "$S" 2>&1)"; then
  echo "FAIL: PUSH_PUBLISHES_FIRST_RELEASE=yes is neither true nor false and must be refused: $out"; exit 1
fi
PUSH_PUBLISHES_FIRST_RELEASE=true; export PUSH_PUBLISHES_FIRST_RELEASE
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='UPSTREAM_VERSION' sh "$S")"
[ "$out" = "SKIP=upstream-unreleased" ] || { echo "FAIL: an ingredient bump on a port whose upstream 1.2 has no -mavericks tag is the push's N=1 to publish, not a repackage: $out"; exit 1; }
git tag 1.2-mavericks.1
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='UPSTREAM_VERSION' sh "$S")"
[ "$out" = "DISPATCH" ] || { echo "FAIL: once 1.2-mavericks.1 is tagged, an ingredient bump is a repackage: $out"; exit 1; }
printf '# x\n\n## Versioning\n\n- rt: port rt/UPSTREAM_VERSION\n' > INGREDIENTS.md; mkdir rt; printf '1.3\n' > rt/UPSTREAM_VERSION
git add -A && git commit -qm two
out="$(CHANGED='pins.env' OWN_UPSTREAM_PATHS='' sh "$S")"
[ "$out" = "SKIP=upstream-unreleased" ] || { echo "FAIL: a named port product's declared upstream file (rt 1.3, untagged) decides too: $out"; exit 1; }
unset PUSH_PUBLISHES_FIRST_RELEASE

cd /
echo "PASS: repackage-decision"
