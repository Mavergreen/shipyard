#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/ingredient-pins.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/ingredient-pins-test.XXXXXX")"; trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q -b main .
git config user.email t@example.com; git config user.name tester
mkdir -p .github/workflows components/golang components/tailscale
printf '1.26.5-mavericks.1\n' > components/golang/version
printf 'REF=v1.102.0\n'       > components/tailscale/version
printf '1.26.5\n'             > UPSTREAM_VERSION
printf 'MLS_VERSION=1.5.2\n'  > versions.sh
git add -A; git commit -qm base

out="$(sh "$S")"
[ -z "$out" ] || { echo "FAIL: no caller workflow (a repo with no ingredients) should be empty, exit 0: got '$out'"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['components/**']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: components/tailscale/version
YML
out="$(sh "$S")"
[ "$out" = components/golang/version ] || { echo "FAIL: inline form (tailscale/container-tools shape) plus own-upstream exclusion: got '$out'"; exit 1; }
out="$(sh "$S" --own-upstream)"
[ "$out" = components/tailscale/version ] || { echo "FAIL: --own-upstream prints the caller's own-upstream-paths: got '$out'"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths:
      - versions.sh        # the shim pin, the CA hash pin
      - UPSTREAM_VERSION   # deliberately listed to prove exclusion works
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: UPSTREAM_VERSION
YML
out="$(sh "$S")"
[ "$out" = versions.sh ] || { echo "FAIL: block form with trailing comments (golang shape); own upstream must be excluded even when watched: got '$out'"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    paths: ['nosuchdir/**']
jobs:
  repackage:
    with:
      own-upstream-paths: ""
YML
out="$(sh "$S")"
[ -z "$out" ] || { echo "FAIL: a glob matching nothing should be empty -- the guard, not this script, is what complains: got '$out'"; exit 1; }

# spec: repackage-decision.sh already understands "pins.env:SWIFT_VERSION" (a KEY inside a
#       shared pin file is the repo's own upstream, not an ingredient). This script once only
#       compared whole paths ([ "$f" = "$o" ]), so "pins.env:SWIFT_VERSION" never matched the bare
#       path "pins.env" and the file was never excluded at all -- on the swift repos' next Swift
#       bump, the notes would list SWIFT_VERSION as a moved ingredient while repackage-decision.sh
#       simultaneously said SKIP=own-upstream-changed.
cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['pins.env']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: pins.env:SWIFT_VERSION
YML
printf 'SWIFT_VERSION="6.3.3"\nLLVM_SHA="aaaa"\n' > pins.env
git add -A; git commit -qm "add swift-shaped pins.env"
out="$(sh "$S")"
[ "$out" = "pins.env:SWIFT_VERSION" ] \
  || { echo "FAIL path:KEY: expected the key-annotated path, got '$out'"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['pins.env']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: pins.env
YML
out="$(sh "$S")"
[ -z "$out" ] || { echo "FAIL: a whole-path own-upstream entry must still exclude the file entirely (no regression from the path:KEY fix): got '$out'"; exit 1; }

# spec: repackage-decision.sh never parses this YAML itself -- GitHub Actions' own engine
#       resolves `with:` before that script sees a plain env var -- so this hand-rolled reader is
#       the only place a block scalar ("own-upstream-paths: |") needs handling, and it must
#       resolve to the same tokens a real YAML parser would. Unused by any family repo today
#       (pre-existing, latent), but must genuinely parse rather than lookalike-exclude nothing.
cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['pins.env', 'other.txt']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: |
        pins.env:SWIFT_VERSION
        other.txt
YML
printf 'x\n' > other.txt
git add -A; git commit -qm "add other.txt, block-scalar own-upstream-paths"
out="$(sh "$S")"
printf '%s\n' "$out" | grep -qx 'pins.env:SWIFT_VERSION' \
  || { echo "FAIL block-scalar: pins.env:SWIFT_VERSION not derived, got '$out'"; exit 1; }
printf '%s\n' "$out" | grep -qx 'other.txt' \
  && { echo "FAIL block-scalar: other.txt should be excluded whole, got '$out'"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['pins.env', 'other.txt']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: |
        pins.env:SWIFT_VERSION
      dispatch-field: other.txt
YML
git add -A; git commit -qm "block-scalar own-upstream-paths with a colliding sibling value"
out="$(sh "$S")"
printf '%s\n' "$out" | grep -qx 'pins.env:SWIFT_VERSION' \
  || { echo "FAIL block-scalar sibling keys: pins.env:SWIFT_VERSION missing, got '$out'"; exit 1; }
printf '%s\n' "$out" | grep -qx 'other.txt' \
  || { echo "FAIL: a real YAML parser ends the block scalar at the first line no MORE indented than \"own-upstream-paths:\" itself -- the reader once terminated inblock only on a column-0 line, so a sibling key's own VALUE (here \"other.txt\", a real watched path) got swallowed into the own-upstream token list and wrongly excluded: block-scalar sibling keys: other.txt wrongly excluded by a sibling key's value, got '$out'"; exit 1; }

# spec: SKILL.md "New-project checklist" step 8 -- a CI-only pin under components/ is excluded
#       from the trigger with a '!' pattern ('!components/longboat/**'). GitHub reads paths in
#       order and the LAST pattern a file matches decides, so this reader must too.
mkdir -p components/longboat
printf '20261027.8\n' > components/longboat/version
printf 'keep\n' > components/longboat/keep
git add -A; git commit -qm "add a CI-only longboat pin"
cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['components/**', '!components/longboat/**']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: components/tailscale/version
YML
out="$(sh "$S")"
[ "$out" = components/golang/version ] \
  || { echo "FAIL: '!components/longboat/**' must exclude what components/** matched, as GitHub's paths filter does, or the notes list a CI-only tool nothing ships as a moved build ingredient (inline form): got '$out'"; exit 1; }

cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths:
      - components/**
      - '!components/longboat/**'   # CI only
      - components/longboat/keep
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: components/tailscale/version
YML
out="$(sh "$S" | tr '\n' ' ')"
[ "$out" = "components/golang/version components/longboat/keep " ] \
  || { echo "FAIL: the last matching pattern decides, as in GitHub's paths filter (block form): a positive pattern after a '!' one re-includes its files, and the '!' still excludes the rest: got '$out'"; exit 1; }

echo "PASS: ingredient-pins"

# spec: scripts/ingredient-pins.sh -- with a "## Declared state" section, it is the
#       source of truth: every entry but `upstream` is an ingredient, and the caller (being retired) is not read
cd "$work" && rm -rf ds && mkdir ds && cd ds
git init -q -b main .; git config user.email t@example.com; git config user.name tester
mkdir -p .github/workflows components/golang components/longboat
printf '1.26.5\n' > UPSTREAM_VERSION; printf 'x\n' > components/golang/version; printf 'y\n' > components/longboat/version
printf 'SWIFT_VERSION=6.2\nLLVM_REF=abc\n' > pins.env
cat > INGREDIENTS.md <<'MD'
# x

## Declared state

- upstream: UPSTREAM_VERSION
- golang: components/golang/version
MD
cat > .github/workflows/repackage-on-ingredient-bump.yml <<'YML'
on:
  push:
    branches: [main]
    paths: ['components/**']
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: UPSTREAM_VERSION
YML
git add -A; git commit -qm ds
out="$(sh "$S")"
[ "$(echo $out)" = "components/golang/version components/longboat/version" ] || { echo "FAIL: while the caller exists, its pins and the declared ones are unioned, each once: got '$out'"; exit 1; }
out="$(sh "$S" .github/workflows/repackage-on-ingredient-bump.yml)"
[ "$(echo $out)" = "components/golang/version components/longboat/version" ] || { echo "FAIL: the same union when the caller is named: got '$out'"; exit 1; }
out="$(sh "$S" --own-upstream)"
[ "$out" = UPSTREAM_VERSION ] || { echo "FAIL: --own-upstream is the declared upstream: got '$out'"; exit 1; }
rm .github/workflows/repackage-on-ingredient-bump.yml
out="$(sh "$S")"
[ "$out" = components/golang/version ] || { echo "FAIL: with the caller gone, the declared state alone names the pins (no test-only longboat): got '$out'"; exit 1; }

# spec: tests/ingredient-pins-test.sh -- swift's shape: the upstream is one KEY of a shared pins file, the file's other keys are ingredients
cat > INGREDIENTS.md <<'MD'
# x

## Declared state

- upstream: pins.env:SWIFT_VERSION
- llvm: pins.env:LLVM_REF
- golang: components/golang/version
MD
out="$(sh "$S" | tr '\n' ' ')"
[ "$out" = "pins.env:SWIFT_VERSION components/golang/version " ] || { echo "FAIL: a file holding the upstream KEY is printed in the path:KEY exclusion form, once: got '$out'"; exit 1; }
out="$(sh "$S" --own-upstream)"
[ "$out" = pins.env:SWIFT_VERSION ] || { echo "FAIL: --own-upstream keeps the path:KEY form: got '$out'"; exit 1; }
echo "PASS declared state"
