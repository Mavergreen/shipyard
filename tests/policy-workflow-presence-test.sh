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
# spec: scripts/check-family-conventions.sh -- use executable shell argv for the exact legacy notes path forms.
cat > "$w/notes-wrapper.yml" <<'YAML'
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: sh -e "${SHIPYARD_SCRIPTS}/release-notes-file.sh" "$TAG" "$FULL" Widget
      - run: OLD="$(sh ./build/release-notes-file.sh "$TAG" "$FULL" Widget)"
      - run: sh /usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts/release-notes-file.sh
      - shell: python
        run: sh ./build/release-notes-file.sh
      - working-directory: vendor
        run: sh ./build/release-notes-file.sh
      - run: sh './notes-examples/release-notes-file.sh'
      - run: sh '$SHIPYARD_SCRIPTS/release-notes-file.sh'
      - run: sh -s ./build/release-notes-file.sh
      - run: echo 'sh ./build/release-notes-file.sh'
      - if: false
        run: sh ./build/release-notes-file.sh
      - run: |
          cat <<'EXAMPLE'
          sh ./build/release-notes-file.sh
          EXAMPLE
YAML
sh "$runner" --notes-wrapper-evidence "$w/notes-wrapper.yml" > "$w/notes-wrapper"
awk -F '\t' '$1=="fact" && $2=="notes-wrapper" {n++} END {exit n!=3}' "$w/notes-wrapper" \
  || { echo 'FAIL: expected only the three active legacy notes wrapper forms'; cat "$w/notes-wrapper";exit 1; }
sh "$runner" "$w/notes-wrapper.yml" > "$w/notes-wrapper-default"
awk -F '\t' '$1=="fact" && $2=="notes-wrapper" {n++} END {exit n!=0}' "$w/notes-wrapper-default"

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
 for shell_mode in 'sh -n' 'bash -en';do
  awk -v shell_mode="$shell_mode" '/run: sh .*run-repo-tests[.]sh/ {sub(/run: sh /,"run: " shell_mode " ")} {print}' \
    "$work/original" > "$variant"
  if (cd "$work/ok" && sh "$S") > "$w/syntax-only.log" 2>&1;then
   echo "FAIL: $shell_mode syntax checking satisfied the ordinary suite check"
   exit 1
  fi
  grep -q 'no workflow runs them' "$w/syntax-only.log"
 done
 awk '/run: sh .*run-repo-tests[.]sh/ {sub(/run: sh /,"run: sh -e ")} {print}' "$work/original" > "$variant"
 (cd "$work/ok" && sh "$S") > "$w/shell-execution.log" 2>&1 || { cat "$w/shell-execution.log";exit 1; }
 for runner_args in '--inspect-crash tests/a-test.sh tests/a-test.sh' '--inspect-bats tests/a-test.sh' \
                    '--classify tests/a-test.sh 0 tests/a-test.sh';do
  awk -v args="$runner_args" '/run: sh .*run-repo-tests[.]sh/ {$0=$0 " " args} {print}' "$work/original" > "$variant"
  if (cd "$work/ok" && sh "$S") > "$w/runner-inspection.log" 2>&1;then
   echo "FAIL: run-repo-tests.sh $runner_args satisfied the ordinary suite check"
   exit 1
  fi
  grep -q 'no workflow runs them' "$w/runner-inspection.log"
 done
 # spec: scripts/policy/workflow/legacy-presence-argv.awk -- a script-shaped argument to a stdin shell is data.
 awk '/run: sh .*run-repo-tests[.]sh/ {sub(/run: sh /,"run: sh -s ");$0=$0 " < /dev/null"} {print}' "$work/original" > "$variant"
 if (cd "$work/ok" && sh "$S") > "$w/stdin-only.log" 2>&1;then
  echo 'FAIL: a script operand to sh -s satisfied the ordinary suite check'
  exit 1
 fi
 grep -q 'no workflow runs them' "$w/stdin-only.log"
 awk '/run: sh .*run-repo-tests[.]sh/ {sub(/run: sh /,"run: sh -- ")} {print}' "$work/original" > "$variant"
 (cd "$work/ok" && sh "$S") > "$w/shell-delimiter.log" 2>&1 || { cat "$w/shell-delimiter.log";exit 1; }
 sed 's|sh "\$SHIPYARD_SCRIPTS/run-repo-tests.sh"|shipyard-ctest --test-dir out --output-on-failure|' "$work/original" > "$variant"
 (cd "$work/ok" && sh "$S") > "$w/ctest-execution.log" 2>&1 || { cat "$w/ctest-execution.log";exit 1; }
 awk '{print} /run-repo-tests[.]sh"/ {print "      - run: echo \"example --notes-file dist/unused.md\""}' "$work/original" > "$variant"
 (cd "$work/ok" && sh "$S") > "$w/quoted-notes.log" 2>&1 || { cat "$w/quoted-notes.log";exit 1; }
)
legacy
printf 'PASS: policy-workflow-presence\n'
