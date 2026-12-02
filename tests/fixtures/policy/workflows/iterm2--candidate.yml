name: candidate

# spec: candidates/README.md "Status" -- a tracked candidate upstream (candidates/<version>, on branch
#       candidate-<version>) is cross-built and its drivers and tests run on Mac OS X 10.9. Nothing here
#       packages, signs, tags or publishes, so a candidate can never be offered as an update.
on:
  push:
    branches: ['candidate-**']
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: candidate-${{ github.ref }}
  cancel-in-progress: true

jobs:
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md check 38 -- what Linux can check
  #       runs before a scarce macOS runner is spent
  gate:
    runs-on: ubuntu-latest
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - name: The branch names a tracked candidate
        run: |
          set -eu
          u="${GITHUB_REF_NAME#candidate-}"
          [ "$u" != "$GITHUB_REF_NAME" ] && [ -f "candidates/$u/UPSTREAM_VERSION" ] \
            || { echo "::error::branch $GITHUB_REF_NAME names no tracked candidate (candidates/<version>)"; exit 1; }
      - name: Ingredient pins are well declared
        run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh"
      - name: The family conventions
        run: sh "$SHIPYARD_SCRIPTS/check-family-conventions.sh" .

  build:
    needs: [gate]
    runs-on: macos-26
    timeout-minutes: 180
    steps:
      - uses: actions/checkout@v7
        with: { fetch-depth: 0, persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - name: Which candidate this branch carries, and where the build goes
        run: |
          set -eu
          u="${GITHUB_REF_NAME#candidate-}"
          [ "$u" != "$GITHUB_REF_NAME" ] && [ -f "candidates/$u/UPSTREAM_VERSION" ] \
            || { echo "::error::branch $GITHUB_REF_NAME names no tracked candidate (candidates/<version>)"; exit 1; }
          { echo "U=$u"; echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build"; echo "B=$RUNNER_TEMP/mm-build/iterm2-candidate"; echo "E=$RUNNER_TEMP/evidence"; } >> "$GITHUB_ENV"
          # spec: release.yml "Build out of tree" -- VERSION is resolved before the tree is recorded, or the
          #       configure writes it and the clean-tree check fails; a candidate ships under its own
          #       identity, so this version only satisfies the configure
          sh "$SHIPYARD_SCRIPTS/release-version.sh" --product iterm2 --mode auto > VERSION
      - name: Record the pre-build tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record
      - name: Install the pinned Longboat and its 10.9 SDK, then the pinned clang22-cross and Recaulk
        run: |
          set -eu
          d="$RUNNER_TEMP/pinned"
          pin() { tr -d '[:space:]' < "components/$1/version"; }
          inst() { sudo installer -pkg "$1" -target / || { sudo tail -80 /var/log/install.log; exit 1; }; }
          lb="$(pin longboat)"
          inst "$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" longboat "$lb" "longboat-$lb.pkg" "$d")"
          sudo /usr/local/mavergreen/longboat/bin/longboat sdk install 10.9
          cl="$(pin clang22)"
          inst "$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" clang-22 "$cl" "mavericks-clang-22-cross-$cl.pkg" "$d")"
          rc="$(pin recaulk)"
          inst "$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" recaulk "$rc" "recaulk-$rc.pkg" "$d")"
      - name: Prepare the candidate's verified inputs (its own pins and patches)
        run: sh build/candidate.sh "$U" "$RUNNER_TEMP/inputs"
      - name: Cross-build the candidate and its updater for x86_64 10.9, with the build's evidence
        run: |
          set -eu
          shipyard-cmake --preset x86_64 -B "$B" -DITERM_INPUTS_FILE="$RUNNER_TEMP/inputs/inputs.cmake"
          sh build/record-build.sh "$B" "$E"
      - name: The driver tests, packed for the 10.9 guest
        run: |
          set -eu
          shipyard-cmake --build "$B" --target drivers
          sh build/pack-drivers.sh "$B" "$RUNNER_TEMP/drivers.tar"
      - name: The candidate gate, against this build
        env:
          ITERM_CANDIDATE_BUILD_DIR: ${{ env.B }}
        run: sh tests/candidate-test.sh
      - uses: actions/upload-artifact@v7
        with: { name: drivers, path: "${{ runner.temp }}/drivers.tar" }
      - uses: actions/upload-artifact@v7
        if: always()
        with: { name: build-evidence, path: "${{ runner.temp }}/evidence" }
      - name: The build must not have written into the source tree
        run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"

  vm-test:
    needs: [build]
    runs-on: ubuntu-latest
    timeout-minutes: 120
    # platform: mavericks-vm pulls and pushes the family's cached guest image with this token
    #           (Mavergreen/mavericks-vm README, `token`); it grants nothing on this repository
    permissions:
      contents: read
      packages: write
    steps:
      - uses: actions/checkout@v7
        with: { persist-credentials: false }
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - uses: actions/download-artifact@v8
        with: { name: drivers, path: "${{ runner.temp }}/in" }
      - name: Bring shipyard and the drivers into the workspace the guest gets
        run: |
          set -eu
          cp -R "$(dirname "$SHIPYARD_SCRIPTS")" .shipyard
          cp "$RUNNER_TEMP/in/drivers.tar" drivers.tar
      # spec: INGREDIENTS.md "Conformance deviations" on-target:gui -- the guest has no GUI session, so
      #       run-packed-drivers.sh names the table's window-server drivers NOT RUN and fails on any other skip
      - name: Run the candidate's drivers and the repo's tests on Mac OS X 10.9
        uses: Mavergreen/mavericks-vm@v1
        with:
          image-key: ${{ secrets.MAVERICKS_VM_KEY }}
          cpu: '4'
          mem: '8192'
          envs: 'SHIPYARD_VERSION'
          copyback: false
          run: |
            sw_vers
            export SHIPYARD_SCRIPTS="$PWD/.shipyard/scripts"
            mkdir drivers && tar -xf drivers.tar -C drivers
            ok=0
            sh build/run-packed-drivers.sh "$PWD/drivers" || ok=1
            sh "$SHIPYARD_SCRIPTS/run-repo-tests.sh" || ok=1
            exit "$ok"

  required:
    name: required (candidate)
    if: always()
    needs: [gate, build, vm-test]
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with: { needs: "${{ toJSON(needs) }}" }
