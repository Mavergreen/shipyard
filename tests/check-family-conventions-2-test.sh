#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"

# spec: scripts/policy/explain/version-wrapper-tracked.md -- check 7c measures the typed
#       current root workflow call and Git membership, including nonignored missing files.
mkrepo "$work/wrapper"
d=$work/wrapper
flow="$d/.github/workflows/developer-version.yml"
cat > "$work/wrapper.yml" <<'YAML'
name: Developer version
on: push
jobs:
  version:
    runs-on: ubuntu-latest
    steps:
      - name: Read version using checked-out sources
        run: |
          version="$(sh -e ./build/version.sh auto)"
          printf '%s\n' "$version"
YAML
cp "$work/wrapper.yml" "$flow"
git -C "$d" add .github/workflows/developer-version.yml
if message=$(cd "$d" && sh "$S" 2>&1); then
  echo 'FAIL: authored wrapper invocation passed with no tracked build/version.sh'; exit 1
fi
printf '%s\n' "$message" | grep -q 'requires tracked build/version.sh'
printf '#!/bin/sh\nexit 0\n' > "$d/build/version.sh"
if message=$(cd "$d" && sh "$S" 2>&1); then
  echo 'FAIL: untracked version wrapper satisfied the authored invocation'; exit 1
fi
printf '%s\n' "$message" | grep -q 'requires tracked build/version.sh'
git -C "$d" add build/version.sh
if ! message=$(cd "$d" && sh "$S" 2>&1); then
  echo "FAIL: tracked version wrapper should pass: $message"; exit 1
fi
git -C "$d" rm -f -q build/version.sh
awk '/        run:/ {print "        working-directory: subproject"} {print}' "$work/wrapper.yml" > "$flow"
if ! message=$(cd "$d" && sh "$S" 2>&1); then
  echo "FAIL: nonroot invocation should not require a root wrapper: $message"; exit 1
fi


awk '/        run: [|]$/ {print; print "          echo cd subproject"; next} {print}' "$work/wrapper.yml" > "$flow"
if message=$(cd "$d" && sh "$S" 2>&1); then
  echo 'FAIL: mentioning cd as text excused a definite root wrapper call'; exit 1
fi
printf '%s\n' "$message" | grep -q 'requires tracked build/version.sh'
mkdir -p "$d/subproject/build"
printf '#!/bin/sh\nexit 0\n' > "$d/subproject/build/version.sh"
git -C "$d" add subproject/build/version.sh
awk '/        run: [|]$/ {print; print "          cd subproject || exit 1"; next} {print}' "$work/wrapper.yml" > "$flow"
if ! message=$(cd "$d" && sh "$S" 2>&1); then
  echo "FAIL: a relative call after shell directory change must not require root build/version.sh: $message"; exit 1
fi
awk '{print} /printf/ {print "          cd subproject || exit 1"}' "$work/wrapper.yml" > "$flow"
if message=$(cd "$d" && sh "$S" 2>&1); then
  echo 'FAIL: a later shell directory change excused a definite root wrapper call'; exit 1
fi
printf '%s\n' "$message" | grep -q 'requires tracked build/version.sh'
awk '/        run:/ {print "        working-directory: ${{ vars.SOURCE }}"} {print}' "$work/wrapper.yml" > "$flow"
if ! message=$(cd "$d" && sh "$S" 2>&1); then
  echo "FAIL: the legacy gate should keep its scope when the wrapper root is opaque: $message"; exit 1
fi

mkrepo "$work/r2"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n| I | Pinned in | Renovate | On a bump |\n|---|---|---|---|\n| Swift | `build.sh` | ❌ untracked | manual |\n' \
  > "$work/r2/INGREDIENTS.md"
if out="$(cd "$work/r2" && sh "$S" 2>&1)"; then echo "FAIL untracked ingredient should fail"; exit 1; fi
printf '%s\n' "$out" | grep -qi 'customManager\|renovate' || { echo "FAIL should name the fix: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- but a genuinely UNTRACKABLE input (no datasource exists -- golang's CA bundle) is allowed
#       when it says so. The rule is "wire it or explain why you cannot", not "never write ❌".
mkrepo "$work/r3"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n| I | Pinned in | Renovate | On a bump |\n|---|---|---|---|\n| CA bundle | `vendor/cacert.pem` | ❌ **untrackable — manual refresh** (see below) | watched path |\n' \
  > "$work/r3/INGREDIENTS.md"
(cd "$work/r3" && sh "$S" >/dev/null) || { echo "FAIL declared-untrackable should pass"; exit 1; }

mkrepo "$work/r9-lookalike"
printf '\n| Some input | build/pin | ❌ untrackableish | used by build |\n' >> "$work/r9-lookalike/INGREDIENTS.md"
if out="$(cd "$work/r9-lookalike" && sh "$S" 2>&1)";then
  echo 'FAIL 9: a token merely beginning with untrackable should fail';exit 1
fi
printf '%s\n' "$out" | grep -qF 'INGREDIENTS.md marks an ingredient as not auto-updating'

mkrepo "$work/r9-unterminated"
printf '\n| Some input | build/pin | ❌ untracked | used by build |' >> "$work/r9-unterminated/INGREDIENTS.md"
if out="$(cd "$work/r9-unterminated" && sh "$S" 2>&1)";then
  echo 'FAIL 9: a final marked ingredient line without a newline should fail';exit 1
fi
printf '%s\n' "$out" | grep -qF 'INGREDIENTS.md marks an ingredient as not auto-updating'
mkrepo "$work/r9-explicit"
printf '\n| Some input | build/pin | ❌ Untrackable: fixture input | used by build |' >> "$work/r9-explicit/INGREDIENTS.md"
(cd "$work/r9-explicit" && sh "$S" >/dev/null) ||
  { echo 'FAIL 9: an exact Untrackable token should pass';exit 1; }

# spec: scripts/check-family-conventions.sh -- a release shipping a new upstream links upstream's notes: the repo commits the hook that
#       says where, or says in INGREDIENTS.md why there is nothing to link.
mkrepo "$work/u1"; (cd "$work/u1" && git rm -q --cached build/upstream-release-notes-url.sh && rm -r build) || exit 1
if out="$(cd "$work/u1" && sh "$S" 2>&1)"; then echo "FAIL no hook and no reason should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'upstream-release-notes-url.sh' || { echo "FAIL should name the hook: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'No upstream release notes:' || { echo "FAIL should name the declaration: $out"; exit 1; }
printf '# Build ingredients\n\n## Versioning\n\n- port\n\nNo upstream release notes: this repo is its own upstream.\n' > "$work/u1/INGREDIENTS.md"
(cd "$work/u1" && sh "$S" >/dev/null) || { echo "FAIL: the declaration, with a reason (a self-upstream repo; a bundle), is the other way to comply -- should pass"; exit 1; }
printf '# Build ingredients\n\n## Versioning\n\n- port\n\nNo upstream release notes:\n' > "$work/u1/INGREDIENTS.md"
if (cd "$work/u1" && sh "$S" >/dev/null 2>&1); then echo "FAIL: an empty reason is not a reason -- a reasonless declaration should fail"; exit 1; fi

mkrepo "$work/u11-reason"
(cd "$work/u11-reason" && git rm -fq build/upstream-release-notes-url.sh) || exit 1
for candidate in prose repeated;do
  case "$candidate" in
    prose) printf '# Build ingredients\n\n## Versioning\n\n- port\n\nExample: No upstream release notes: this is documentation.\n';;
    repeated) printf '# Build ingredients\n\n## Versioning\n\n- port\n\nNo upstream release notes: first explanation.\nNo upstream release notes: second explanation.\n';;
  esac > "$work/u11-reason/INGREDIENTS.md"
  if out="$(cd "$work/u11-reason" && sh "$S" 2>&1)";then
    echo "FAIL 11: $candidate must not satisfy the unique upstream notes reason";exit 1
  fi
  printf '%s\n' "$out" | grep -qF 'No upstream release notes:'
done
mkrepo "$work/u2"; (cd "$work/u2" && mkdir scripts && git mv build/upstream-release-notes-url.sh scripts/) || exit 1
[ -f "$work/u2/scripts/upstream-release-notes-url.sh" ] && [ ! -e "$work/u2/build/upstream-release-notes-url.sh" ] \
  || { echo "FAIL fixture: hook did not move to scripts/"; exit 1; }
(cd "$work/u2" && sh "$S" >/dev/null) || { echo "FAIL: the swift repos keep their scripts, and so the hook, in scripts/ -- a hook there should pass"; exit 1; }
# spec: scripts/check-family-conventions.sh -- a hook that exists but is not committed is the trap: a .gitignore'd build/ drops it
#       without a word (macports-legacy-support ignores build/ wholesale), and CI's fresh
#       checkout never sees it.
mkrepo "$work/u3"; (cd "$work/u3" && git rm -q --cached build/upstream-release-notes-url.sh && printf 'build/\n' >> .gitignore) || exit 1
if out="$(cd "$work/u3" && sh "$S" 2>&1)"; then echo "FAIL an uncommitted hook should fail"; exit 1; fi
printf '%s\n' "$out" | grep -qi 'not committed' || { echo "FAIL should say it is not committed: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh check 11 -- a directory or link is not a tracked hook file.
for hook_kind in directory linked missing;do
 hook_repo=$work/u11-$hook_kind
 mkrepo "$hook_repo"
 hook=$hook_repo/build/upstream-release-notes-url.sh
 case "$hook_kind" in
  directory)
   git -C "$hook_repo" rm -qf build/upstream-release-notes-url.sh
   mkdir -p "$hook"
   printf '%s\n' 'a tracked child is not a hook' > "$hook/child"
   git -C "$hook_repo" add build
   ;;
  linked)
   git -C "$hook_repo" rm -qf build/upstream-release-notes-url.sh
   printf '#!/bin/sh\nprintf "https://example.invalid/notes/%%s\\n" "$1"\n' > "$hook_repo/note-source"
   mkdir -p "$hook_repo/build"
   ln -s ../note-source "$hook"
   git -C "$hook_repo" add build note-source
   ;;
  missing) rm "$hook" ;;
 esac
 hook_status=0
 (cd "$hook_repo" && sh "$S") > "$work/$hook_kind.log" 2>&1 || hook_status=$?
 if [ "$hook_status" = 0 ];then
  printf 'FAIL: ordinary Check 11 accepted %s hook\n' "$hook_kind"
  cat "$work/$hook_kind.log"
  exit 1
 fi
 grep -qF 'build/upstream-release-notes-url.sh must be a committed, readable regular file' "$work/$hook_kind.log"
 printf 'PASS: ordinary Check 11 refused %s hook\n' "$hook_kind"
done
hook_repo=$work/u11-directory
printf '\nNo upstream release notes: the fixtures test the reason alternative.\n' >> "$hook_repo/INGREDIENTS.md"
(cd "$hook_repo" && sh "$S") > "$work/reason.log" 2>&1 || { cat "$work/reason.log";exit 1; }
printf '%s\n' 'PASS: an explicit reason still satisfies ordinary Check 11'

# spec: a workflow that signs must call scan-for-key.yml -- publish-release.yml refuses a signed
#       release without its record, and a missing job should fail a PR here, not a release there.
mkrepo "$work/k"
# spec: scripts/check-family-conventions.sh check 23 -- a signing workflow builds a pkg too
#       (check 21's fallback), so it needs stage_product.sh the same as a direct pkgbuild caller.
printf '      - run: sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product w --feed-dir dist --pkg dist/x.pkg\n      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n      - run: sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage --product w --name W --version 1 --scripts-out scr\n' \
  >> "$work/k/.github/workflows/release.yml"
(cd "$work/k" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/k" && sh "$S" 2>&1)"; then echo "FAIL a signing workflow with no scan job should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'scan-for-key.yml' || { echo "FAIL should name scan-for-key.yml: $out"; exit 1; }
cat >> "$work/k/.github/workflows/release.yml" <<'YML'
  scan:
    needs: [build]
    if: always()
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with: { artifact: dist }
YML
(cd "$work/k" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/k" && sh "$S" >/dev/null) || { echo "FAIL a signing workflow with a scan job should pass: $(cd "$work/k" && sh "$S" 2>&1)"; exit 1; }

# spec: scripts/check-family-conventions.sh check 12 -- an independently triggered scan cannot supply the signing run's record.
signs "$work/scan-run" 'sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product w --feed-dir dist --pkg dist/x.pkg'
scan_repo=$work/scan-run
release_workflow=$scan_repo/.github/workflows/release.yml
awk '
  /^  publish:$/ {
    print
    print "    needs: [vm-test, version-check]"
    print "    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1"
    print "    with: { version: 1.0.0-mavericks.1, product: w, artifact: dist }"
    replacing=1
    next
  }
  /^  scan:$/ { exit }
  /^  build:$/ {
    replacing=0
    print
    print "    runs-on: ubuntu-latest"
    next
  }
  /^  [^ ]/ { replacing=0 }
  !replacing { print }
' "$release_workflow" > "$work/release"
mv "$work/release" "$release_workflow"
cat > "$scan_repo/.github/workflows/separate-scan.yml" <<'YML'
on: workflow_dispatch
jobs:
  scan:
    permissions: { actions: read, contents: read }
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with: { artifact: dist }
    secrets: inherit
YML
git -C "$scan_repo" add -A
if out=$(cd "$scan_repo" && sh "$S" 2>&1);then
  echo 'FAIL: Check 12 accepted a scan from an independent workflow run'
  exit 1
fi
printf '%s\n' "$out" | grep -F 'the same release workflow must call scan-for-key.yml' >/dev/null
cp "$release_workflow" "$work/unbound-release"
sed 's/sh "\$SHIPYARD_SCRIPTS\/sign_and_appcast[.]sh"/sh -n "$SHIPYARD_SCRIPTS\/sign_and_appcast.sh"/' "$work/unbound-release" > "$release_workflow"
(cd "$scan_repo" && sh "$S") || exit 1
cp "$work/unbound-release" "$release_workflow"
cat >> "$release_workflow" <<'YML'
  scan:
    if: false
    permissions: { actions: read, contents: read }
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with: { artifact: dist }
    secrets: inherit
YML
if out=$(cd "$scan_repo" && sh "$S" 2>&1);then
  echo 'FAIL: Check 12 accepted a disabled scan inside the release workflow'
  exit 1
fi
printf '%s\n' "$out" | grep -F 'the same release workflow must call scan-for-key.yml' >/dev/null
sed 's/needs: \[vm-test, version-check\]/needs: [vm-test, version-check, scan]/' "$work/unbound-release" > "$release_workflow"
cat >> "$release_workflow" <<'YML'
  scan:
    needs: [build]
    if: always()
    permissions: { actions: read, contents: read }
    uses: ./.github/workflows/scan-wrapper.yml
    secrets: inherit
YML
cat > "$scan_repo/.github/workflows/scan-wrapper.yml" <<'YML'
on: workflow_call
jobs:
  scan:
    permissions: { actions: read, contents: read }
    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1
    with: { artifact: dist }
    secrets: inherit
YML
git -C "$scan_repo" add -A
(cd "$scan_repo" && sh "$S") || exit 1
awk '
  /^    uses: [.]\/[.]github\/workflows\/scan-wrapper[.]yml$/ {
    print "    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1"
    print "    with: { artifact: dist }"
    next
  }
  { print }
' "$release_workflow" > "$work/release"
mv "$work/release" "$release_workflow"
git -C "$scan_repo" add .github/workflows/release.yml
(cd "$scan_repo" && sh "$S") || exit 1

SA='sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh"'
signs "$work/sa1" "$SA --product w --feed-dir dist --pkg dist/x.pkg"
(cd "$work/sa1" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 12: a one-line call with --product and --feed-dir passes: $(cd "$work/sa1" && sh "$S" 2>&1)"; exit 1; }
signs "$work/sa2" "# $SA --pkg x > dist/appcast.xml
$SA \\
  --product w --channel-title W \\
  --feed-dir dist --pkg dist/x.pkg 2>&1
echo signed > dist/log.txt"
(cd "$work/sa2" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 12: a call continued over lines passes, and a later command's redirect is not its: $(cd "$work/sa2" && sh "$S" 2>&1)"; exit 1; }
signs "$work/sa3" "$SA --pkg dist/x.pkg > dist/appcast.xml"
sa_refused "$work/sa3" "the retired '--pkg ... > dist/appcast.xml' call"
signs "$work/sa4" "$SA \\
  --product w \\
  --pkg dist/x.pkg"
sa_refused "$work/sa4" "a continued call with no --feed-dir"
signs "$work/sa5" "$SA --product w --feed-dir dist --pkg dist/x.pkg > dist/w.xml"
sa_refused "$work/sa5" "a call that redirects its stdout"
signs "$work/sa6" "$SA --product w --feed-dir dist --pkg dist/x.pkg
$SA --product w-cross --pkg dist/y.pkg"
sa_refused "$work/sa6" "a second call without --feed-dir"

# spec: scripts/check-family-conventions.sh check 12 -- prose in one argument cannot supply two required options.
signs "$work/sa-title-flags" "$SA --channel-title 'Release --product w --feed-dir dist' --pkg dist/x.pkg"
sa_refused "$work/sa-title-flags" "a channel title containing both required flag spellings"
signs "$work/sa-empty" "$SA --product '' --feed-dir dist --pkg dist/x.pkg"
sa_refused "$work/sa-empty" "a literally empty product operand"
signs "$work/sa-empty-later" "$SA --product w --feed-dir dist --feed-dir '' --pkg dist/x.pkg"
sa_refused "$work/sa-empty-later" "a later feed-dir operand overriding an earlier one"
signs "$work/sa-title-valid" "$SA --product w --feed-dir dist --channel-title 'Release --product w --feed-dir dist' --pkg dist/x.pkg 2>&1"
(cd "$work/sa-title-valid" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 12: actual flags and a title containing flag spellings should pass"; exit 1; }
signs "$work/sa-open" "$SA --product w --feed-dir dist --pkg dist/x.pkg \$SIGN_ARGS"
(cd "$work/sa-open" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 12: the legacy dynamic operand case should remain accepted"; exit 1; }

# spec: SKILL.md "Renovate & automerge" -- a pin on a -mavericks.N release must be read with
#       versioning that COMPARES N. Renovate's default coerces the suffix away, so .1 and .4
#       compare equal and the bot proposes nothing: swift-runtime's swift-toolchain pin sat at
#       6.3.3-mavericks.1 while .4 shipped, with a manager wired and green.
MMVER='regex:^(?<major>\\d+)\\.(?<minor>\\d+)\\.(?<patch>\\d+)-mavericks\\.(?<build>\\d+)$'
mkrepo "$work/mv"   # swift-runtime's shape: an inline pin in a shared file, default versioning
printf 'TOOLCHAIN_REF="6.3.3-mavericks.1"\n' > "$work/mv/build.sh"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"customManagers":[{"customType":"regex","managerFilePatterns":["/^build\\.sh$/"],"matchStrings":["TOOLCHAIN_REF=\"(?<currentValue>[^\"]+)\""],"depNameTemplate":"Mavergreen/swift-toolchain","datasourceTemplate":"github-releases"}]}' \
  > "$work/mv/.github/renovate.json"
(cd "$work/mv" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/mv" && sh "$S" 2>&1)"; then echo "FAIL a -mavericks.N pin with default versioning should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'Mavergreen/swift-toolchain' || { echo "FAIL should name the dep: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'mavericks' || { echo "FAIL should name the -mavericks.N versioning: $out"; exit 1; }
# spec: with the family's versioning regex (container-tools/tailscale tracking golang), it must
#       pass.
{
  sed '$s/}]}$//' "$work/mv/.github/renovate.json"
  printf ',"versioningTemplate":"%s"}]}\n' "$MMVER"
} > "$work/renovate-with-counter"
mv "$work/renovate-with-counter" "$work/mv/.github/renovate.json"
(cd "$work/mv" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/mv" && sh "$S" >/dev/null) || { echo "FAIL a -mavericks.N pin with the family versioning should pass"; exit 1; }
# spec: scripts/check-family-conventions.sh -- but a regex that matches the version without capturing N is the same bug, spelled
#       differently.
mkrepo "$work/mv2"
printf '6.3.3-mavericks.1\n' > "$work/mv2/components-version"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"customManagers":[{"customType":"regex","managerFilePatterns":["/^components-version$/"],"matchStrings":["^(?<currentValue>.+?)\\s*$"],"depNameTemplate":"x","datasourceTemplate":"github-releases","versioningTemplate":"regex:^(?<major>\\d+)\\.(?<minor>\\d+)\\.(?<patch>\\d+)"}]}' \
  > "$work/mv2/.github/renovate.json"
(cd "$work/mv2" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/mv2" && sh "$S" >/dev/null 2>&1); then echo "FAIL versioning that ignores N should fail"; exit 1; fi
# spec: scripts/check-family-conventions.sh -- and a pin that is NOT a -mavericks.N release needs nothing (openssh's own upstream, tag
#       form).
mkrepo "$work/mv3"
printf 'V_9_9_P2\n' > "$work/mv3/components-version"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"customManagers":[{"customType":"regex","managerFilePatterns":["/^components-version$/"],"matchStrings":["^(?<currentValue>V_[0-9_P]+)\\s*$"],"depNameTemplate":"openssh/openssh-portable","datasourceTemplate":"github-tags"}]}' \
  > "$work/mv3/.github/renovate.json"
(cd "$work/mv3" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/mv3" && sh "$S" >/dev/null) || { echo "FAIL a non-mavericks pin should pass"; exit 1; }

# spec: scripts/policy/workflow/history-probe.sh -- ordinary validation refuses a proved shallow source checkout.
mkrepo "$work/version-history"
history_release="$work/version-history/.github/workflows/release.yml"
cp "$history_release" "$work/history-original"
history_variant() {
  awk -v depth="$1" -v repair="$2" '
    /^  version-check:/ {version=1}
    version && /^    steps:/ {
      print
      print "      - uses: actions/checkout@v7"
      print "        with:"
      print "          persist-credentials: false"
      if(depth!="default")print "          fetch-depth: " depth
      if(repair=="yes")print "      - run: git fetch --unshallow"
      version=0
      next
    }
    {print}
  ' "$work/history-original" > "$history_release"
}
for checkout_depth in default 2; do
  history_variant "$checkout_depth" no
  if out="$(cd "$work/version-history" && sh "$S" 2>&1)";then
    echo "FAIL: the ordinary gate accepted a proved shallow checkout ($checkout_depth)"
    exit 1
  fi
  printf '%s\n' "$out" | grep -F 'version command reads an earlier shallow checkout' >/dev/null \
    || { echo "FAIL: the ordinary gate should explain the shallow history: $out";exit 1; }
done
history_variant 0 no
(cd "$work/version-history" && sh "$S" >/dev/null) \
  || { echo 'FAIL: complete version history should pass the ordinary gate';exit 1; }
history_variant default yes
(cd "$work/version-history" && sh "$S" >/dev/null) \
  || { echo 'FAIL: a separate history preparation step stays outside the ordinary scope';exit 1; }

# spec: SKILL.md "Family conventions" check 14 -- the release body comes from the shared
#       generator, and every consumer reads that same file. Before Plan 2 six products published
#       "Automated release for Mac OS X 10.9 (Mavericks)." as their entire notes and tailscale
#       published an empty body; all 13 now call release-notes.sh. Check 5 only asks whether SOME
#       notes reached the release, which --generate-notes and a printf redirect both satisfy.
#       This is the strong form, and it fails on the PR rather than at release time. mkrepo's
#       baseline already IS the compliant shape (generator --out dist/RELEASE_NOTES.md, publisher
#       --notes-file dist/RELEASE_NOTES.md), so `mkrepo` alone covers the passing case; each
#       fixture below breaks exactly one thing -- starting with no generator at all: a repo that
#       publishes some body, but not this family's.
mkrepo "$work/g1"
grep -v 'release-notes\.sh' "$work/ok/.github/workflows/release.yml" > "$work/g1/.github/workflows/release.yml"
if out="$(cd "$work/g1" && sh "$S" 2>&1)"; then echo "FAIL a repo with no generator call should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'release-notes.sh' || { echo "FAIL should name the generator: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- an active legacy wrapper is drift even beside a direct generator.
mkrepo "$work/g-legacy-mixed"
cat >> "$work/g-legacy-mixed/.github/workflows/release.yml" <<'YML'
      - shell: bash
        run: |
          OLD="$(sh "$SHIPYARD_SCRIPTS/release-notes-file.sh" "$TAG" "$FULL" Widget)"
          printf '%s\n' "$OLD"
YML
if out="$(cd "$work/g-legacy-mixed" && sh "$S" 2>&1)"; then
  echo 'FAIL: a direct generator must not excuse an active legacy notes wrapper'
  exit 1
fi
printf '%s\n' "$out" | grep -F 'calls legacy release-notes-file.sh' >/dev/null \
  || { echo "FAIL: the gate should identify the active notes wrapper: $out";exit 1; }

# spec: scripts/check-family-conventions.sh -- disabled release steps and authored examples do not invoke the wrapper.
mkrepo "$work/g-legacy-examples"
cat >> "$work/g-legacy-examples/.github/workflows/release.yml" <<'YML'
      - shell: bash
        run: |
          echo 'sh "$SHIPYARD_SCRIPTS/release-notes-file.sh" "$TAG" "$FULL" Widget'
          sh '$SHIPYARD_SCRIPTS/release-notes-file.sh' "$TAG" "$FULL" Widget
      - if: false
        shell: bash
        run: sh "$SHIPYARD_SCRIPTS/release-notes-file.sh" "$TAG" "$FULL" Widget
YML
(cd "$work/g-legacy-examples" && sh "$S" >/dev/null) \
  || { echo "FAIL: legacy notes examples must not fail the gate: $(cd "$work/g-legacy-examples" && sh "$S" 2>&1)";exit 1; }

# spec: check-release-notes.sh is the PUBLISHER's shape gate, a different script. A substring
#       match on "release-notes.sh" would let a repo that only runs the shape gate pass while
#       writing no body.
mkrepo "$work/g1b"
sed -e 's|sh "$SHIPYARD_SCRIPTS/release-notes\.sh" .*|sh "$SHIPYARD_SCRIPTS/check-release-notes.sh" dist/RELEASE_NOTES.md|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g1b/.github/workflows/release.yml"
if out="$(cd "$work/g1b" && sh "$S" 2>&1)"; then echo "FAIL check-release-notes.sh must not count as the generator"; exit 1; fi
printf '%s\n' "$out" | grep -q 'no workflow builds the release body' || { echo "FAIL should fail for the missing generator, not something else: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- logs and unrelated outputs are not evidence of a release-notes producer.
mkrepo "$work/g-decoy"
sed -e 's|sh "$SHIPYARD_SCRIPTS/release-notes\.sh" .*|echo "$SHIPYARD_SCRIPTS/release-notes.sh" --out dist/RELEASE_NOTES.md|' \
  -e '/--product Widget --min-os/d' "$work/ok/.github/workflows/release.yml" > "$work/g-decoy/.github/workflows/release.yml"
if out="$(cd "$work/g-decoy" && sh "$S" 2>&1)"; then echo "FAIL printing the generator command should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'no workflow builds the release body' || { echo "FAIL should name the missing direct call: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the effective workflow shell determines whether a notes call can run.
mkrepo "$work/g-python"
generator_workflow=$work/g-python/.github/workflows/release.yml
notes_shell_fixture() {
  awk -v workflow_shell="$1" -v job_shell="$2" -v step_shell="$3" '
    /^jobs:$/ && workflow_shell!="" {
      print "defaults:"
      print "  run:"
      print "    shell: " workflow_shell
    }
    /^  version-check:$/ && workflow_shell!="" {
      print
      print "    defaults:"
      print "      run:"
      print "        shell: bash"
      next
    }
    /^  build:$/ && job_shell!="" {
      print
      print "    defaults:"
      print "      run:"
      print "        shell: " job_shell
      next
    }
    /^      - run: [|]$/ && step_shell!="" {
      if (getline command > 0 && command ~ /release-notes[.]sh/) {
        print "      - shell: " step_shell
        print "        run: |"
      } else print
      print command
      next
    }
    { print }
  ' "$work/ok/.github/workflows/release.yml" > "$generator_workflow"
}
for interpreter_case in workflow job step;do
  case "$interpreter_case" in
    workflow) notes_shell_fixture python '' '' ;;
    job) notes_shell_fixture bash python '' ;;
    step) notes_shell_fixture '' bash python ;;
  esac
  if out=$(cd "$work/g-python" && sh "$S" 2>&1);then
    echo "FAIL: Check 14 accepted a notes generator in Python from the $interpreter_case shell"
    exit 1
  fi
  printf '%s\n' "$out" | grep -F 'no workflow builds the release body' >/dev/null
done
notes_shell_fixture python bash ''
(cd "$work/g-python" && sh "$S") || exit 1
notes_shell_fixture '' python bash
(cd "$work/g-python" && sh "$S") || exit 1

mkrepo "$work/g-document"
sed -e 's|sh "$SHIPYARD_SCRIPTS/release-notes\.sh" .*|true|' \
  -e '/--product Widget --min-os/d' "$work/ok/.github/workflows/release.yml" > "$work/g-document/.github/workflows/release.yml"
cat >> "$work/g-document/.github/workflows/release.yml" <<'YML'
      - run: |
          cat <<'EXAMPLE'
          sh "$SHIPYARD_SCRIPTS/release-notes.sh" --out dist/RELEASE_NOTES.md
          EXAMPLE
      - if: ${{ false }}
        run: sh "$SHIPYARD_SCRIPTS/release-notes.sh" --out dist/RELEASE_NOTES.md
YML
if out="$(cd "$work/g-document" && sh "$S" 2>&1)"; then echo "FAIL example text and disabled steps cannot produce notes"; exit 1; fi
printf '%s\n' "$out" | grep -q 'no workflow builds the release body' || { echo "FAIL should refuse inactive producer evidence: $out"; exit 1; }

mkrepo "$work/g-other-output"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file dist/fake.md|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g-other-output/.github/workflows/release.yml"
cat >> "$work/g-other-output/.github/workflows/release.yml" <<'YML'
      - run: sh scripts/unrelated.sh --out dist/fake.md
YML
if out="$(cd "$work/g-other-output" && sh "$S" 2>&1)"; then echo "FAIL another script cannot vouch for a Markdown output"; exit 1; fi
printf '%s\n' "$out" | grep -q 'the generator does not write: --notes-file dist/fake.md' || { echo "FAIL should name the mismatched producer: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a hand-written body is the exact regression this check exists for, in the printf-redirect
#       shape.
mkrepo "$work/g2"
sed -e 's|sh "$SHIPYARD_SCRIPTS/release-notes\.sh" .*|printf "## %s\\n\\nAutomated release.\\n" "$FULL" > dist/RELEASE_NOTES.md|' \
  -e '/--product Widget --min-os/d' "$work/ok/.github/workflows/release.yml" > "$work/g2/.github/workflows/release.yml"
if out="$(cd "$work/g2" && sh "$S" 2>&1)"; then echo "FAIL a hand-written body should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'hand-writes the release body' || { echo "FAIL should say it is hand-written: $out"; exit 1; }

# spec: and in the copy-a-committed-file shape (porthole shipped its README.md as the body of
#       every release). The generator call stays, so this is caught by the redirect/cp clause and
#       nothing else.
mkrepo "$work/g3"
cat >> "$work/g3/.github/workflows/release.yml" <<'YML'
      - run: cp release-notes/README.md dist/RELEASE_NOTES.md
YML
if out="$(cd "$work/g3" && sh "$S" 2>&1)"; then echo "FAIL copying a committed file in as the body should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'hand-writes the release body' || { echo "FAIL should say it is hand-written: $out"; exit 1; }

# spec: and in the directory that is NOT dist/. magic-trackpad2 stages its body at
#       build/RELEASE_NOTES.md, so a hand-write check anchored on dist/ passes every test above
#       while leaving the one repo that uses another directory completely uncovered -- which is
#       what a mutation run found here. The directory is the caller's business; the FILE is what
#       only the generator may write.
mkrepo "$work/g3b"
cat >> "$work/g3b/.github/workflows/release.yml" <<'YML'
      - run: printf '## %s\n\nAutomated release.\n' "$FULL" > build/RELEASE_NOTES.md
YML
if out="$(cd "$work/g3b" && sh "$S" 2>&1)"; then echo "FAIL a hand-written body outside dist/ should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'hand-writes the release body' || { echo "FAIL should say it is hand-written: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- but COPYING the generated body somewhere else is reading it, not writing it. A repo
#       staging the file into an artifact does exactly this, and flagging it would fail a correct
#       repo.
mkrepo "$work/g3c"
cat >> "$work/g3c/.github/workflows/release.yml" <<'YML'
      - run: cp dist/RELEASE_NOTES.md "$RUNNER_TEMP/keep.md"
YML
(cd "$work/g3c" && sh "$S" >/dev/null) || { echo "FAIL copying the generated body OUT must not be read as hand-writing it"; exit 1; }

# spec: scripts/check-family-conventions.sh -- GitHub's autogenerated notes are a commit list, not the Sparkle <description> a 10.9 user
#       reads. It satisfies check 5, which is exactly why 14 has to reject it by name.
mkrepo "$work/g4"
cat >> "$work/g4/.github/workflows/release.yml" <<'YML'
      - run: gh release create "$TAG" --generate-notes
YML
if out="$(cd "$work/g4" && sh "$S" 2>&1)"; then echo "FAIL --generate-notes should fail"; exit 1; fi
printf '%s\n' "$out" | grep -qi 'autogenerated' || { echo "FAIL should name the autogenerated body: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the appcast must read the file the generator wrote, or the Release page and the update
#       dialog tell two different stories.
mkrepo "$work/g5"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file release-notes/README.md|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g5/.github/workflows/release.yml"
if out="$(cd "$work/g5" && sh "$S" 2>&1)"; then echo "FAIL a notes file the generator never wrote should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'the generator does not write' || { echo "FAIL should say the generator does not write it: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'release-notes/README.md' || { echo "FAIL should name the offending path: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- now the four shapes the REAL repos use, each of which a plausible check gets wrong.
#       magic-trackpad2 stages its body at build/RELEASE_NOTES.md and QUOTES the value. A check
#       anchored on dist/ fails it; a character class that excludes the quote captures an EMPTY
#       value and fails it too (and swift-runtime, which quotes a dist/ path).
mkrepo "$work/g6"
sed -e 's|--out dist/RELEASE_NOTES\.md|--out build/RELEASE_NOTES.md|' \
    -e 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file "build/RELEASE_NOTES.md"|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g6/.github/workflows/release.yml"
(cd "$work/g6" && sh "$S" >/dev/null) || { echo "FAIL a quoted build/ notes path should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and the quote must actually be STRIPPED, not merely survived. A pattern that excludes the
#       quote from the value captures an EMPTY string, which word-splits away to nothing and
#       leaves the subset loop with no members at all -- so the case above would keep passing for
#       entirely the wrong reason, with the comparison silently switched off for the two repos
#       that quote. A mutation run found this. A WRONG quoted path is what tells the two apart.
mkrepo "$work/g6b"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file "release-notes/README.md"|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g6b/.github/workflows/release.yml"
if out="$(cd "$work/g6b" && sh "$S" 2>&1)"; then echo "FAIL a quoted notes path the generator never wrote should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'release-notes/README.md' || { echo "FAIL should name the unquoted path: $out"; exit 1; }

# spec: --out is not release-notes.sh's flag alone -- container-tools and tailscale pass --out
#       "$PKG" to cmake/package_pkg.sh. That must not make "$PKG" an acceptable --notes-file.
mkrepo "$work/g7"
cat >> "$work/g7/.github/workflows/release.yml" <<'YML'
      - run: sh cmake/package_pkg.sh --out "$PKG" --version "$VER"
YML
(cd "$work/g7" && sh "$S" >/dev/null) || { echo "FAIL a packaging step's --out must not fail the repo"; exit 1; }
# spec: the .md filter is what stops a packaging --out from vouching for a notes file. Spelled
#       with a LITERAL .pkg: a "$PKG" on the --notes-file side is skipped as unresolvable (see
#       g12 below) and would prove nothing about the filter.
mkrepo "$work/g7b"
cat >> "$work/g7b/.github/workflows/release.yml" <<'YML'
      - run: sh cmake/package_pkg.sh --out dist/tool.pkg --version "$VER"
      - run: sh "$SHIPYARD_SCRIPTS/gen_appcast.sh" --notes-file dist/tool.pkg
YML
if out="$(cd "$work/g7b" && sh "$S" 2>&1)"; then echo "FAIL a packaging --out must not vouch for a non-.md notes file"; exit 1; fi
printf '%s\n' "$out" | grep -q 'dist/tool.pkg' || { echo "FAIL should name the non-.md notes file: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the comparison is between WHOLE values. A --notes-file that is a strict SUFFIX of a real
#       --out value is a genuinely different file, and a substring match would wave it through.
mkrepo "$work/g5c"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file NOTES.md|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g5c/.github/workflows/release.yml"
if out="$(cd "$work/g5c" && sh "$S" 2>&1)"; then echo "FAIL a notes file that is only a SUFFIX of the --out path should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'notes-file NOTES.md' || { echo "FAIL should name the suffix path: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a repo that routes ONE path through a variable is more self-consistent than one spelling
#       it twice, and the two sides simply cannot be compared as text. Failing it would tell a
#       correct repo to "pass the same path release-notes.sh was given as --out" -- which it did.
#       Unresolvable values are skipped.
mkrepo "$work/g12"
sed -e 's|--out dist/RELEASE_NOTES\.md|--out "$NOTES"|' \
    -e 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file "$NOTES"|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g12/.github/workflows/release.yml"
(cd "$work/g12" && sh "$S" >/dev/null) || { echo "FAIL a notes path routed through a variable should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and a workflow expression the same way. Unskipped, the value stops at the first space and
#       the failure message named the garbage '${{'.
mkrepo "$work/g12b"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file "${{ steps.notes.outputs.path }}"|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g12b/.github/workflows/release.yml"
(cd "$work/g12b" && sh "$S" >/dev/null) || { echo "FAIL a notes path from a workflow expression should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- but skipping the unresolvable ones must not switch the comparison off: a LITERAL mismatch
#       in the same repo still fails.
mkrepo "$work/g12c"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file "$NOTES" --notes-file release-notes/README.md|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g12c/.github/workflows/release.yml"
if out="$(cd "$work/g12c" && sh "$S" 2>&1)"; then echo "FAIL a literal mismatch alongside a variable one should still fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'release-notes/README.md' || { echo "FAIL should name the literal mismatch: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a flag and its value need not share a line. Reproduced against openssh's real main by
#       changing nothing but whitespace: the captured --out value became the backslash, the .md
#       filter dropped it, and the repo was told to "pass the same path release-notes.sh was
#       given as --out" -- which it did. No repo wraps this way today, so this is a cosmetic
#       reformat away, not live; a reformat must not redden a repo.
mkrepo "$work/g17"
sed 's|--product Widget --min-os 10.9.5 --out dist/RELEASE_NOTES\.md|--product Widget --min-os 10.9.5 \\\
            --out \\\
            dist/RELEASE_NOTES.md|' "$work/ok/.github/workflows/release.yml" > "$work/g17/.github/workflows/release.yml"
grep -q '^ *--out \\$' "$work/g17/.github/workflows/release.yml" \
  || { echo "FAIL test setup did not produce a line-wrapped --out"; exit 1; }
(cd "$work/g17" && sh "$S" >/dev/null) || { echo "FAIL a line-wrapped --out value should pass"; exit 1; }

mkrepo "$work/g18"
sed -e 's|--out dist/RELEASE_NOTES\.md|--out=dist/RELEASE_NOTES.md|' \
    "$work/ok/.github/workflows/release.yml" > "$work/g18/.github/workflows/release.yml"
grep -q -e '--out=dist/RELEASE_NOTES\.md' "$work/g18/.github/workflows/release.yml" \
  || { echo "FAIL test setup did not produce an --out=VALUE form"; exit 1; }
(cd "$work/g18" && sh "$S" >/dev/null) \
  || { echo "FAIL --out=VALUE is the same command as --out VALUE, and a repo that writes the equals form must not be told it reads a notes file the generator does not write: the flag/value separator is a character class, not a literal space"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the same on the reading side, which wraps just as legally. A block scalar, because that
#       is where a wrapped shell command can legally live: folding a plain `run:` scalar over two
#       lines would change what the shell is handed, and a fixture has to be a repo someone could
#       really write.
mkrepo "$work/g17b"
grep -v 'notes-file' "$work/ok/.github/workflows/release.yml" > "$work/g17b/.github/workflows/release.yml"
cat >> "$work/g17b/.github/workflows/release.yml" <<'YML'
      - run: |
          sh "$SHIPYARD_SCRIPTS/gen_appcast.sh" --notes-file \
            dist/RELEASE_NOTES.md
YML
(cd "$work/g17b" && sh "$S" >/dev/null) || { echo "FAIL a line-wrapped --notes-file value should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and joining the continuation must not be a way to switch the comparison off: a WRONG
#       path, wrapped, still fails and is still named. Without this, "wrapped values are skipped"
#       would pass the two cases above while checking nothing.
mkrepo "$work/g17c"
grep -v 'notes-file' "$work/ok/.github/workflows/release.yml" > "$work/g17c/.github/workflows/release.yml"
cat >> "$work/g17c/.github/workflows/release.yml" <<'YML'
      - run: |
          sh "$SHIPYARD_SCRIPTS/gen_appcast.sh" --notes-file \
            release-notes/README.md
YML
if out="$(cd "$work/g17c" && sh "$S" 2>&1)"; then echo "FAIL a wrapped notes path the generator never wrote should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'release-notes/README.md' || { echo "FAIL should name the wrapped mismatch: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- 1password, ed25519, signal-desktop and swift-toolchain pass no --notes-file at all: they
#       stage no appcast from the notes. The subset loop is then empty, which is correct and not
#       a gap.
mkrepo "$work/g8" novm
grep -v 'notes-file' "$work/g8/.github/workflows/release.yml" > "$work/g8/release.yml"
mv "$work/g8/release.yml" "$work/g8/.github/workflows/release.yml"
cat >> "$work/g8/.github/workflows/release.yml" <<'YML'
  publish:
    needs: [version-check]
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
YML
(cd "$work/g8" && sh "$S" >/dev/null) || { echo "FAIL a repo that stages no appcast from the notes should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- porthole's feed-porthole moving-tag release passes a bare --notes "<text>" to gh release.
#       That is a feed pointer, not a product release body, and failing it would redden a
#       correct repo. golang does the same for each go-line feed.
mkrepo "$work/g9"
cat > "$work/g9/.github/workflows/feed.yml" <<'YML'
on: workflow_dispatch
jobs:
  feed:
    runs-on: ubuntu-latest
    steps:
      - run: |
          gh release create feed-porthole --title 'Porthole appcast' \
            --notes "Sparkle appcast for Porthole; asset replaced every release, tag never moves."
YML
(cd "$work/g9" && git add -A) || exit 1
(cd "$work/g9" && sh "$S" >/dev/null) || { echo "FAIL a bare --notes on a moving-tag feed release must not fail"; exit 1; }

# spec: scripts/check-family-conventions.sh -- golang renders TWO appcasts from one body. The comparison is between SETS, so the same
#       path read twice is one member, not a duplicate to complain about.
mkrepo "$work/g10"
cat >> "$work/g10/.github/workflows/release.yml" <<'YML'
      - run: |
          sh "$SHIPYARD_SCRIPTS/gen_appcast.sh" --notes-file dist/RELEASE_NOTES.md --out-x dist/x.xml
          sh "$SHIPYARD_SCRIPTS/gen_appcast.sh" --notes-file dist/RELEASE_NOTES.md --out-n dist/n.xml
YML
(cd "$work/g10" && sh "$S" >/dev/null) || { echo "FAIL two appcasts from one body should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- prose about a rule is not the rule being obeyed or broken. This family documents its
#       conventions in the very workflows they govern, so every clause here false-POSITIVES on
#       comments unless comment lines are dropped: appending any ONE of these four to openssh's
#       real main reddened it, and @v1 would have carried that to twelve repos within minutes. A
#       maintainer writing the rule down must not be the thing that breaks the rule.
mkrepo "$work/g13"
cat >> "$work/g13/.github/workflows/release.yml" <<'YML'
      - run: |
          # was: printf "x" > dist/RELEASE_NOTES.md -- never again
          # never: cp release-notes/README.md dist/RELEASE_NOTES.md
          # NOT --generate-notes here: it cannot say which ingredient moved
          # do not write --notes-file release-notes/README.md
          true
YML
(cd "$work/g13" && sh "$S" >/dev/null) || { echo "FAIL comments describing the banned shapes must not fail a correct repo"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and the other direction, which is the reason to filter in ci_mentions rather than only
#       where a false positive stung: a repo whose ONLY mention of the generator is a comment is
#       not wired up. magic-trackpad2 carries five such comment mentions beside its one real
#       invocation, so an unfiltered clause 1 kept printing "ok" with that invocation replaced by
#       `:`.
mkrepo "$work/g14"
sed 's|sh "$SHIPYARD_SCRIPTS/release-notes\.sh" .*|# TODO: rewire sh "$SHIPYARD_SCRIPTS/release-notes.sh" here|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g14/.github/workflows/release.yml"
if out="$(cd "$work/g14" && sh "$S" 2>&1)"; then echo "FAIL a generator mentioned only in a comment is not wired up"; exit 1; fi
printf '%s\n' "$out" | grep -q 'no workflow builds the release body' || { echo "FAIL should say the generator is not called: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and the residual the filter deliberately accepts, which is load-bearing rather than a
#       tolerated wart: container-tools writes
#       `--out dist/RELEASE_NOTES.md   # becomes the Release body`. A line that carries CODE plus
#       a trailing comment is not a comment line, and dropping it would drop a real --out.
mkrepo "$work/g15"
sed 's|--out dist/RELEASE_NOTES\.md|--out dist/RELEASE_NOTES.md   # becomes the Release body|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g15/.github/workflows/release.yml"
(cd "$work/g15" && sh "$S" >/dev/null) || { echo "FAIL a trailing inline comment must not hide a real --out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the comment filter lives in ci_mentions, so checks 2, 5 and 12 get it too -- a comment
#       should not vouch for wiring anywhere. A repo whose only mention of the test runner is a
#       comment has unrun tests.
mkrepo "$work/g16"
sed 's|- run: sh "$SHIPYARD_SCRIPTS/run-repo-tests\.sh"|# we should run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g16/.github/workflows/release.yml"
if out="$(cd "$work/g16" && sh "$S" 2>&1)"; then echo "FAIL a test runner mentioned only in a comment should fail check 2"; exit 1; fi
printf '%s\n' "$out" | grep -q 'no workflow runs them' || { echo "FAIL should say the tests are not run: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a check-14 failure must ACCUMULATE like every other, not abort the run: this gate reports
#       all its failures at once, and a check 14 that killed the script under set -eu would take
#       the "ok" guard and any future check 15 with it. So a repo that breaks 14 AND an earlier
#       check must report both.
mkrepo "$work/g11"; rm -f "$work/g11/INGREDIENTS.md"
sed 's|--notes-file dist/RELEASE_NOTES\.md|--notes-file release-notes/README.md|' \
  "$work/ok/.github/workflows/release.yml" > "$work/g11/.github/workflows/release.yml"
out="$(cd "$work/g11" && sh "$S" 2>&1 || true)"
printf '%s\n' "$out" | grep -q 'INGREDIENTS.md' || { echo "FAIL check 3 should still be reported: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'the generator does not write' || { echo "FAIL check 14 should still be reported: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a failing run must NOT also print "ok". The success line used to sit mid-script, so
#       checks appended after it (7, 8, 9) printed "check-family-conventions: ok" and THEN failed
#       -- the exact "output says it passed while it did not" shape these gates exist to prevent.
mkrepo "$work/ok2"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n| I | P | Renovate | On a bump |\n|---|---|---|---|\n| X | `y` | ❌ untracked | manual |\n' \
  > "$work/ok2/INGREDIENTS.md"
out="$(cd "$work/ok2" && sh "$S" 2>&1 || true)"
printf '%s\n' "$out" | grep -q 'check-family-conventions: ok' \
  && { echo "FAIL a failing run printed ok: $out"; exit 1; }

# spec: SKILL.md "Family conventions" check 15 -- delegates to check-comments.sh, so these
#       fixtures prove the WIRING, not the scanner (tests/check-comments-test.sh already covers the
#       scanner's rules in detail). comment-reasons here mirrors this repo's own root file
#       (platform, spec) so the fixture reasons match what check-comments.sh actually ships with.
mkrepo "$work/cm1"
mkdir -p "$work/cm1/scripts"
printf '#!/bin/sh\n# an untagged comment\nexit 0\n' > "$work/cm1/scripts/x.sh"
printf 'platform\nspec\n' > "$work/cm1/comment-reasons"
(cd "$work/cm1" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/cm1" && sh "$S" 2>&1)"; then echo "FAIL: an untagged comment, with comment-reasons present, should fail"; exit 1; fi
printf '%s\n' "$out" | grep -qi 'cite a reason' || { echo "FAIL should name what to cite: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the same fixture, tagged, must pass: the check is
#       satisfied by a reason, not by removing the comment.
mkrepo "$work/cm2"
mkdir -p "$work/cm2/scripts"
printf '#!/bin/sh\n# platform: a fact about the platform or a tool\nexit 0\n' > "$work/cm2/scripts/x.sh"
printf 'platform\nspec\n' > "$work/cm2/comment-reasons"
(cd "$work/cm2" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/cm2" && sh "$S" >/dev/null) || { echo "FAIL: a comment tagged # platform: should pass"; exit 1; }

# spec: SKILL.md "Comments cite a reason" -- check-comments.sh itself exits 0 with
#       no comment-reasons file; this fixture is the load-bearing proof that the WIRING preserves
#       that opt-in. check-family-conventions.sh runs in 14 consumers through a moving @v1 tag --
#       without this passing, the day check 15 lands is the day all 14 go red on an untagged
#       comment nobody there has swept yet.
mkrepo "$work/cm3"
mkdir -p "$work/cm3/scripts"
printf '#!/bin/sh\n# an untagged comment\nexit 0\n' > "$work/cm3/scripts/x.sh"
(cd "$work/cm3" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/cm3" && sh "$S" >/dev/null) || { echo "FAIL: no comment-reasons file at all must pass despite an untagged comment -- this is the opt-in promise"; exit 1; }

echo "PASS: check-family-conventions-2"
