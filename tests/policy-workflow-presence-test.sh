#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/workflow-mentions-comment-boundary.md -- preserve active workflow commands while ignoring quoted and commented mentions.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
runner=$here/scripts/policy/workflow/legacy-presence.sh
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-workflow-presence.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/prose.yml" <<'YAML'
name: "Docs for publish-release.yml and scan-for-key.yml"
on: workflow_dispatch
jobs:
  tests:
    runs-on: ubuntu-latest
    steps:
      - name: "A sample sh run-repo-tests.sh, ctest, build/version.sh and --notes-file"
        run: |
          # sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
          # gh release create "$TAG" --generate-notes
          printf '%s\n' 'sh build/version.sh auto'
          echo 'sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --notes-file dist/a.md'
          echo 'gh release create "$TAG" --generate-notes'
          echo 'cp README.md dist/RELEASE_NOTES.md'
          echo 'echo hi > dist/RELEASE_NOTES.md'
          echo 'sh scripts/assert-tree-clean.sh --record'
          echo 'sh scripts/check-artifact-conformance.sh'
          echo 'The fixture package is product.pkg'
          gh release create "$TAG" --generate-notes=false
          shipyard-ctest --version
          ctest --help
          shipyard-ctest -N
          shipyard-ctest --test-dir out "--show-only=json-v1"
          ctest --preset ci --output-on-failure --show-only
          echo 'ctest --version'
          cat <<'EXAMPLE'
          sh scripts/run-repo-tests.sh
          echo hi > dist/RELEASE_NOTES.md
          EXAMPLE
      - if: false
        run: sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"
YAML
sh "$runner" "$w/prose.yml" > "$w/prose"
[ ! -s "$w/prose" ] || { cat "$w/prose";exit 1; }
cat > "$w/active.yml" <<'YAML'
on: workflow_dispatch
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: |
          sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh"    # discovered suite
          ctest --test-dir out                      # native CMake suite
          sh -e build/version.sh auto               # actual wrapper
          sh scripts/assert-tree-clean.sh --record  # record before work
          sh scripts/assert-tree-clean.sh           # assert after work
          sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" \
            --notes-file="dist/RELEASE_NOTES.md" --pkg "dist/product.pkg"
          sh scripts/check-artifact-conformance.sh < facts
          sh scripts/gen_appcast.sh "Widget" "$V" "$URL" 10.9.5 dist/RELEASE_NOTES.md
          cp README.md dist/RELEASE_NOTES.md         # actual output
          printf '%s\n' example >> dist/RELEASE_NOTES.md
          gh release create "$TAG" --generate-notes=true # actual option
      - uses: softprops/action-gh-release@v3
        with:
          body_path: dist/RELEASE_NOTES.md
  publish:
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
  scan:
    uses: ./.github/workflows/scan-for-key.yml
YAML
sh "$runner" "$w/active.yml" > "$w/active"
awk -F '\t' '$1=="fact" {print $2 "\t" $3}' "$w/active" | LC_ALL=C sort -u > "$w/observed"
cat > "$w/expected" <<'EXPECTED'
artifact-conformance	-
body-path	-
ctest	-
generated-notes	-
notes-file	dist/RELEASE_NOTES.md
notes-write	-
package-artifact	-
publish	-
run-repo-tests	-
scan-key	-
sign-appcast	-
tree-check	-
tree-record	-
version-wrapper	-
EXPECTED
diff -u "$w/expected" "$w/observed"
legacy() (
 here=$here/tests
 . "$here/lib/conventions_fixture.sh"
 variant=$work/ok/.github/workflows/release.yml
 cp "$variant" "$work/original"
 sed 's|run: sh .*run-repo-tests[.]sh.*|run: echo "example sh scripts/run-repo-tests.sh"|' "$work/original" > "$variant"
 if (cd "$work/ok" && sh "$S") > "$w/no-suite.log" 2>&1;then
  echo 'FAIL: workflow prose satisfied the real legacy suite check'
  exit 1
 fi
 grep -q 'no workflow runs them' "$w/no-suite.log"
 sed 's|sh "\$SHIPYARD_SCRIPTS/run-repo-tests.sh"|shipyard-ctest --version|' "$work/original" > "$variant"
 if (cd "$work/ok" && sh "$S") > "$w/ctest-version.log" 2>&1;then
  echo 'FAIL: a CTest version query satisfied the ordinary suite check'
  exit 1
 fi
 grep -q 'no workflow runs them' "$w/ctest-version.log"
 sed 's|sh "\$SHIPYARD_SCRIPTS/run-repo-tests.sh"|shipyard-ctest --test-dir out --output-on-failure|' "$work/original" > "$variant"
 (cd "$work/ok" && sh "$S") > "$w/ctest-execution.log" 2>&1 || { cat "$w/ctest-execution.log";exit 1; }
 awk '{print} /run-repo-tests[.]sh"/ {print "      - run: echo \"example --notes-file dist/unused.md\""}' "$work/original" > "$variant"
 (cd "$work/ok" && sh "$S") > "$w/quoted-notes.log" 2>&1 || { cat "$w/quoted-notes.log";exit 1; }
)
legacy
printf 'PASS: policy-workflow-presence\n'
