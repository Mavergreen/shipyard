#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="${SHIPYARD_TEST_SCRIPTS:-$here/../scripts}/check-ingredient-pins.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/check-ingredient-pin.XXXXXX")"; trap 'rm -rf "$work"' EXIT
# spec: scripts/policy/registry.tsv -- publish the exact Swift tag and package-path derivation check.
sh "$here/../scripts/policy-check.sh" --list > "$work/registry"
awk -F '\t' '$1=="derived-pins" && $2=="implemented" {n++} END{exit n!=1}' "$work/registry" || {
 echo 'FAIL: derived-pins is absent from implemented policy coverage'
 exit 1
}
rm "$work/registry"
cd "$work"
git init -q -b main .
git config user.email t@example.com; git config user.name tester
mkdir -p .github/workflows components/golang components/tailscale
printf '1.26.5-mavericks.1\n' > components/golang/version
printf 'REF=v1.102.0\n'       > components/tailscale/version
git add -A; git commit -qm base

sh "$S" >/dev/null || { echo "FAIL: no caller (legacysupport has no ingredients) should pass trivially"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: ['components/**']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: components/tailscale/version
YML
sh "$S" >/dev/null || { echo "FAIL sound declaration should pass"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: ['componentz/**']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: ""
YML
if sh "$S" >/dev/null 2>&1; then echo "FAIL: a glob matching nothing must fail loudly, or a typo would thin the notes silently -- empty expansion should fail"; exit 1; fi

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: ['components/tailscale/version']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: components/tailscale/version
YML
if sh "$S" >/dev/null 2>&1; then echo "FAIL: every watched path being own-upstream leaves nothing to describe -- all-excluded should fail"; exit 1; fi

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: ['components/**', 'untracked.txt']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: ""
YML
printf 'x\n' > untracked.txt
sh "$S" >/dev/null || { echo "FAIL: an untracked file never enters the list, since expansion is over tracked files -- untracked-but-unmatched should still pass"; exit 1; }

printf 'SWIFT_VERSION=6.3.3\nOTHER_PIN=x\n' > pins.env
git add pins.env; git commit -qm "add pins.env"
cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: ['pins.env']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: pins.env:SWIFT_VERSION
YML
sh "$S" >/dev/null || { echo "FAIL: the swift-repo own-upstream form (path:KEY) must not be tested as a git path with the key still attached, since pins.env:SWIFT_VERSION is never a tracked file, only pins.env is -- path:KEY own-upstream form should pass"; exit 1; }

# spec: scripts/policy/explain/derived-pins.md -- equal evaluated values do not certify an independent source derivation.
cat > swift-fixture <<'PIN'
SWIFT_VERSION="6.4.2"
SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"
LLVM_SWIFT_RELEASE="6.4.2"
LLVM_TAG="swift-${LLVM_SWIFT_RELEASE}-RELEASE"
CMARK_SWIFT_RELEASE="6.4.2"
CMARK_TAG="swift-${CMARK_SWIFT_RELEASE}-RELEASE"
TOOLCHAIN_URL="https://download.swift.org/swift-${SWIFT_VERSION}-release/xcode/${SWIFT_TAG}/${SWIFT_TAG}-osx.pkg"
TOOLCHAIN_ASSET="upstream-swift-$SWIFT_VERSION-RELEASE-osx.pkg"
PIN
cp swift-fixture pins.env
sh "$S" > swift-output
grep -F 'source-derived Swift tags and toolchain paths' swift-output >/dev/null
sed 's/^SWIFT_TAG=.*/SWIFT_TAG="swift-6.4.2-RELEASE"/' swift-fixture > pins.env
if sh "$S" > swift-output 2>&1;then echo 'FAIL: an equal Swift tag literal still has to follow the pin';exit 1;fi
grep -F 'SWIFT_TAG must derive' swift-output >/dev/null
sed 's/^CMARK_TAG=.*/CMARK_TAG="swift-${SWIFT_VERSION}-RELEASE"/' swift-fixture > pins.env
if sh "$S" > swift-output 2>&1;then echo 'FAIL: swift-cmark uses its own independently managed release';exit 1;fi
grep -F 'CMARK_TAG must derive' swift-output >/dev/null
sed 's|^TOOLCHAIN_URL=.*|TOOLCHAIN_URL="https://example.test/swift-6.4.2-RELEASE-osx.pkg?version=${SWIFT_VERSION}"|' swift-fixture > pins.env
if sh "$S" > swift-output 2>&1;then echo 'FAIL: a Swift version query leaves the package path fixed';exit 1;fi
grep -F 'TOOLCHAIN_URL must derive' swift-output >/dev/null
sed 's|^TOOLCHAIN_URL=.*|TOOLCHAIN_URL="https://${SWIFT_VERSION}.example.test/fixed-toolchain.pkg"|' swift-fixture > pins.env
if sh "$S" > swift-output 2>&1;then echo 'FAIL: a Swift version in the host leaves the package path fixed';exit 1;fi
grep -F 'TOOLCHAIN_URL must derive' swift-output >/dev/null
cp swift-fixture pins.env
printf '%s\n' 'TOOLCHAIN_ASSET="upstream-swift-6.4.2-RELEASE-osx.pkg"' >> pins.env
if sh "$S" > swift-output 2>&1;then echo 'FAIL: a second assignment can bypass the working derivation';exit 1;fi
grep -F 'duplicate TOOLCHAIN_ASSET' swift-output >/dev/null
cp swift-fixture pins.env
printf '%s\n' '. "$UNVERIFIED_SCRIPT"' >> pins.env
status=0
sh "$S" > swift-output 2>&1 || status=$?
[ "$status" -eq 2 ] && grep -F 'unsupported Swift pin assignment' swift-output >/dev/null

# spec: scripts/check-ingredient-pins.sh -- one effective git-refs manager captures both source fields at the real watched path.
mkdir -p components/git-tool
cat > components/git-tool/version <<'PIN'
REPO=https://github.com/Example/source.git
REF=v1.2.3
DIGEST=0123456789abcdef0123456789abcdef01234567
PIN
cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: [components/git-tool/version]
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
YML
git add components/git-tool/version
fails_manager() {
  rc=0; sh "$S" > "$work/out" 2> "$work/err" || rc=$?
  [ "$rc" = 1 ] && grep -qF 'one git-refs manager' "$work/err" || {
    printf 'FAIL: %s (status %s)\n' "$1" "$rc"; cat "$work/err"; exit 1;
  }
}
put_manager() {
  printf '%s\n' "$1" > .github/renovate.json
  git add .github/renovate.json
}
put_manager '{"customManagers":[]}'
fails_manager 'a pinned clone without a matching manager is untracked'
put_manager '{"customManagers":[{"customType":"regex","managerFilePatterns":["components/other/version"],"matchStrings":["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],"datasourceTemplate":"git-refs"}]}'
fails_manager 'a manager on another path cannot track the source pin'
put_manager '{"customManagers":[{"customType":"regex","managerFilePatterns":["components/git-tool/version"],"matchStrings":["REF=(?<currentValue>\\S+)","DIGEST=(?<currentDigest>[0-9a-f]{40})"],"packageNameTemplate":"https://github.com/Example/source","datasourceTemplate":"git-refs"}]}'
fails_manager 'disjoint match strings cannot update both values together'
put_manager '{"customManagers":[{"customType":"regex","managerFilePatterns":["components/git-tool/version"],"matchStrings":["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],"datasourceTemplate":"git-refs","autoReplaceStringTemplate":"REF={{{newValue}}}"}]}'
fails_manager 'a replacement that discards DIGEST cannot prove the paired bump'
put_manager '{"customManagers":[{"customType":"regex","managerFilePatterns":["/^components/[^/]+/version$/"],"matchStrings":["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],"datasourceTemplate":"git-refs"}]}'
sh "$S" >/dev/null || { echo 'FAIL: the standard manager should prove one paired source pin'; exit 1; }
# spec: scripts/check-ingredient-pins.sh -- missing CI tooling is an unavailable observation, while regular pin tracking needs only native tools.
mkdir "$work/no-python"
for tool in awk basename cat cmp cp dirname find git grep mktemp mv od perl rm sed sh shasum sort tr; do
  ln -s "$(command -v "$tool")" "$work/no-python/$tool"
done
rc=0; PATH="$work/no-python" sh "$S" > "$work/out" 2> "$work/err" || rc=$?
[ "$rc" = 2 ] && grep -q 'cannot verify git-refs manager .* without Python' "$work/err" || {
  echo "FAIL: missing interpreter must report unavailable CI evidence (status $rc)"; cat "$work/err"; exit 1;
}
cp components/git-tool/version "$work/clone-pin"
printf '1.2.3\n' > components/git-tool/version
PATH="$work/no-python" sh "$S" >/dev/null || { echo 'FAIL: ordinary tracked pins should work without Python'; exit 1; }
cp "$work/clone-pin" components/git-tool/version
printf '# REPO=https://github.com/Example/source.git REF=v1.2.3 DIGEST=0123456789abcdef0123456789abcdef01234567\n' >> components/git-tool/version
fails_manager 'a second match on example text would edit the wrong bytes'

echo "PASS: check-ingredient-pins"
