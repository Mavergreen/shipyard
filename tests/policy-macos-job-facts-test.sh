#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/macos-jobs.sh -- scope Mac runners and smoke dependencies to effective job fields.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-macos-jobs.XXXXXX"); trap 'rm -rf "$w"' EXIT
cat > "$w/release.yml" <<'YAML'
on: push
jobs:
  misleading:
    strategy:
      matrix:
        os: [ubuntu-latest, macos-26]
        axis: [xcode-example]
        exclude:
          - os: macos-26
    runs-on: ${{ matrix.os }}
  listed:
    runs-on: [self-hosted, Xcode-15]
  modern-smoke:
    strategy:
      matrix:
        os: [ubuntu-latest]
        include:
          - os: macos-26
    runs-on: ${{ matrix.os }}
  release:
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    needs: [listed, modern-smoke]
  ship-without-smoke:
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    needs: listed
YAML
sh "$here/scripts/policy/workflow/macos-jobs.sh" "$w/release.yml" > "$w/actual"
printf 'mac\tlisted\nmac\tmodern-smoke\nsmoke\tmodern-smoke\nunneeded\tship-without-smoke\n' > "$w/expected"
diff -u "$w/expected" "$w/actual"
printf 'PASS: policy-macos-job-facts\n'
