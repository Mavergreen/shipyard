#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"

gate() {  # $1 = dir
  (cd "$1" && sh "$S" 2>&1)
}
fails() {  # $1 = label, $2 = dir, $3 = phrase
  out="$(gate "$2")" && { echo "FAIL: $1 must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q -- "$3" || { echo "FAIL: $1 should fail with '$3': $out"; exit 1; }
}
passes() {  # $1 = label, $2 = dir
  out="$(gate "$2")" || { echo "FAIL: $1 must pass: $out"; exit 1; }
}
lacks() {  # $1 = label, $2 = dir, $3 = phrase the output must not carry
  out="$(gate "$2")" || :
  printf '%s\n' "$out" | grep -q -- "$3" && { echo "FAIL: $1 must not report '$3': $out"; exit 1; }
  :
}
add() { (cd "$1" && git add -A) >/dev/null 2>&1; }
rel() { printf '%s/.github/workflows/release.yml' "$1"; }
edit() {  # $1 = dir, $2 = sed script applied to release.yml
  sed "$2" "$(rel "$1")" > "$1/rel.tmp" && mv "$1/rel.tmp" "$(rel "$1")"
}
case_dir() { d="$work/$1"; mkrepo "$d"; }

passes "baseline" "$work/ok"

# spec: SKILL.md "Family conventions" check 40 -- INGREDIENTS.md declares a versioning scheme.
case_dir nover
printf '# Build ingredients\n\n## Conformance deviations\n\n- packager:build/package.sh: fixtures build pkgs with the system packager\n' > "$d/INGREDIENTS.md"; add "$d"
fails "check 40: no ## Versioning" "$d" 'declares no versioning scheme'

case_dir calver
printf '# Build ingredients\n\n## Versioning\n\n- calver\n\n## Conformance deviations\n\n- packager:build/package.sh: fixtures build pkgs with the system packager\n' > "$d/INGREDIENTS.md"; add "$d"
fails "check 40: an unknown scheme" "$d" 'versioning entry .*calver'
fails "check 40: the fix names the grammar" "$d" 'fix the entry it names'

# spec: SKILL.md "Family conventions" check 40b -- release.yml takes its version from release-version.sh.
case_dir vsh
printf '      - run: sh build/version.sh auto\n' >> "$(rel "$d")"; add "$d"
fails "check 40b: build/version.sh" "$d" 'takes its version from version.sh'

case_dir suv
printf '      - run: sh "$SHIPYARD_SCRIPTS/self-upstream-version.sh"\n' >> "$(rel "$d")"; add "$d"
fails "check 40b: self-upstream-version.sh" "$d" 'takes its version from self-upstream-version.sh'

case_dir comment
printf '      # sh "$SHIPYARD_SCRIPTS/resolve-version.sh" is retired\n' >> "$(rel "$d")"; add "$d"
passes "check 40b: a comment naming resolve-version.sh" "$d"

case_dir norv
edit "$d" '/V="$(sh "$SHIPYARD_SCRIPTS\/release-version.sh"/d'; add "$d"
fails "check 40b: no release-version.sh call" "$d" 'never calls release-version.sh'

# spec: scripts/policy/explain/version-derived.md -- a version command counts at shell command position.
case_dir prose-version
printf '%s\n' '      - run: echo "docs name scripts/resolve-version.sh"' >> "$(rel "$d")"; add "$d"
passes "check 40b: alternate deriver in an echo operand" "$d"

case_dir prose-not-source
edit "$d" '/V="$(sh "$SHIPYARD_SCRIPTS\/release-version.sh"/d'
printf '%s\n' '      - run: echo "sh scripts/release-version.sh --product widget"' >> "$(rel "$d")"; add "$d"
fails "check 40b: command-shaped prose cannot supply the version" "$d" 'never calls release-version.sh'

case_dir disabled-version
printf '%s\n' '      - if: false' '        run: sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget' >> "$(rel "$d")"; add "$d"
passes "check 40b: an explicitly disabled step adds no version producer" "$d"

with_version_read() {
  awk -v extra="$2" '{print}
    /V="[$][(]sh .*release-version[.]sh"/ {
      print "          other=\"$(sh \"$SHIPYARD_SCRIPTS/release-version.sh\" --product " extra ")\""
    }
  ' "$(rel "$1")" > "$1/rel.tmp"
  mv "$1/rel.tmp" "$(rel "$1")"; add "$1"
}

case_dir duplicate-version
with_version_read "$d" widget
fails "check 40b: a second version derivation for the same product" "$d" 'derives the release version more than once'

case_dir different-version-product
with_version_read "$d" other-product
passes "check 40b: a distinct product has its own version" "$d"

case_dir previous-version-query
with_version_read "$d" 'widget --previous'
passes "check 40b: an explicit predecessor query does not derive the current version" "$d"

# spec: SKILL.md "Family conventions" check 40c -- a Linux version-check job runs
#       check-release-version.sh --publishing, and every macOS job and the publish job need it.
case_dir novc
edit "$d" 's/^  version-check:/  vcheck:/'; add "$d"
fails "check 40c: no version-check job" "$d" 'no job named version-check'

case_dir vcmac
edit "$d" '/^  version-check:/,/^  [a-z]/s/ubuntu-latest/macos-26/'; add "$d"
fails "check 40c: version-check on macOS" "$d" 'version-check version-check: .*ubuntu-'

# spec: scripts/policy/workflow/macos-jobs.sh -- the ordinary version gate requires a runner proved Ubuntu for every tuple.
case_dir vclookalike
edit "$d" '/^  version-check:/,/^  [a-z]/s/ubuntu-latest/not-ubuntu-latest/'; add "$d"
fails "check 40c: a substring does not identify Ubuntu" "$d" 'version-check version-check: .*ubuntu-'

case_dir vcallubuntu
edit "$d" '/^  version-check:/,/^  [a-z]/s/    runs-on: ubuntu-latest/    strategy: {matrix: {runner: [ubuntu-latest, ubuntu-24.04]}}\
    runs-on: ${{ matrix.runner }}/'; add "$d"
passes "check 40c: all actual matrix runners are Ubuntu" "$d"

case_dir vcmixedunknown
edit "$d" '/^  version-check:/,/^  [a-z]/s/    runs-on: ubuntu-latest/    strategy: {matrix: {runner: [ubuntu-latest, arm-runner]}}\
    runs-on: ${{ matrix.runner }}/'; add "$d"
fails "check 40c: one Ubuntu tuple cannot qualify an unknown runner" "$d" 'version-check version-check: .*ubuntu-'

case_dir vcnopub
edit "$d" 's/ --publishing yes//'; add "$d"
fails "check 40c: version-check without --publishing" "$d" 'version-check version-check: .*--publishing'

# spec: scripts/check-family-conventions.sh check 40c -- the publishing flag diagnostic survives a broken PyYAML import.
no_yaml="$work/no-yaml"
mkdir "$no_yaml"
printf 'raise ImportError("No module named yaml")\n' > "$no_yaml/yaml.py"
if out="$(cd "$d" && PYTHONPATH="$no_yaml" sh "$S" 2>&1)";then
  echo "FAIL: check 40c should reject a missing publishing flag without PyYAML";exit 1
fi
printf '%s\n' "$out" | grep -Fq 'version-check version-check: no step runs check-release-version.sh with --publishing' ||
  { echo "FAIL: check 40c should report the missing publishing flag without PyYAML: $out";exit 1; }

# spec: scripts/check-family-conventions.sh check 40c -- a disabled step cannot validate the release decision.
for inactive in boolean wrapped;do
  case "$inactive" in
    boolean) condition=false ;;
    wrapped) condition='${{ false }}' ;;
  esac
  case_dir "vc-disabled-$inactive"
  awk -v disabled="$condition" '
    /^          sh .*check-release-version[.]sh.*--publishing/ {
      sub(/^[[:space:]]+/, "")
      print "      - run: " $0
      print "        if: " disabled
      next
    }
    { print }
  ' "$(rel "$d")" > "$d/rel.tmp"
  mv "$d/rel.tmp" "$(rel "$d")"
  add "$d"
  fails "check 40c: a disabled step cannot run the publishing check" "$d" 'version-check version-check: no step runs check-release-version.sh'
done

case_dir vc-disabled-job
awk '
  /^  version-check:$/ { print; print "    if: false"; next }
  { print }
' "$(rel "$d")" > "$d/rel.tmp"
mv "$d/rel.tmp" "$(rel "$d")"
add "$d"
fails "check 40c: a disabled version-check job supplies no validation" "$d" 'version-check version-check: no step runs check-release-version.sh'

case_dir vc-disabled-mode
awk -v derive='sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget --mode auto' '
  /^  build:$/ {
    print "      - if: false"
    print "        run: " derive
  }
  { print }
' "$(rel "$d")" > "$d/rel.tmp"
mv "$d/rel.tmp" "$(rel "$d")"
add "$d"
passes "check 40c: a disabled alternate mode leaves the active check unchanged" "$d"

# spec: scripts/policy/workflow/version-linux-steps.awk -- the modern verifier requires a bound helper invocation. Legacy 40c inspects authored command text.
case_dir vcquotedpub
edit "$d" "s@^          sh .*check-release-version[.]sh.*@          printf '%s' 'check-release-version.sh --publishing'@"; add "$d"
lacks "check 40c: quoted helper text is sufficient for the historical predicate" "$d" 'version-check version-check: no step runs'

case_dir vcnomode
edit "$d" 's/release-version.sh" --product widget)/release-version.sh" --product widget --mode "$(sh "$SHIPYARD_SCRIPTS\/release-mode.sh")")/'; add "$d"
fails "check 40c: release-version.sh takes --mode, check-release-version.sh --version does not" "$d" 'version-check version-check: release-version.sh there takes --mode but a check-release-version.sh --version call does not'

case_dir vcmode
edit "$d" 's/release-version.sh" --product widget)/release-version.sh" --product widget --mode "$m")/'
edit "$d" 's/ --publishing yes/ --mode "$m" --publishing yes/'; add "$d"
lacks "check 40c: both calls take --mode" "$d" 'takes --mode'

case_dir vcmodecont
edit "$d" 's/release-version.sh" --product widget)/release-version.sh" --product widget --mode=local)/'
edit "$d" 's/ --publishing yes/ \\\
            --publishing yes --mode local/'; add "$d"
lacks "check 40c: --mode on a continuation line counts" "$d" 'takes --mode'

case_dir vcshipmode
edit "$d" 's/release-version.sh" --product widget)/release-version.sh" --product widget --mode "$m")/'
edit "$d" 's/ --publishing yes/ --mode "$m" --publishing yes/'
edit "$d" 's/^\(          V=.*\)$/\1\
          p="$(sh "$SHIPYARD_SCRIPTS\/check-release-version.sh" --shipping --product widget --sha "$GITHUB_SHA")"/'; add "$d"
lacks "check 40c: a --shipping call needs no --mode" "$d" 'takes --mode'

LINT='  lint:
    runs-on: ubuntu-latest
    steps:
      - run: true'
case_dir maclint
printf '%s\n  mac:\n    runs-on: macos-26\n    needs: [lint]\n    steps:\n      - run: true\n' "$LINT" >> "$(rel "$d")"; add "$d"
fails "check 40c: a macOS job that reaches only lint" "$d" 'version-check mac:'

case_dir macchain
printf '%s\n    needs: [version-check]\n  mac:\n    runs-on: macos-26\n    needs: [lint]\n    steps:\n      - run: true\n' "$LINT" >> "$(rel "$d")"; add "$d"
lacks "check 40c: a macOS job reaching version-check through lint" "$d" 'version-check'

case_dir pubno
edit "$d" 's/needs: \[vm-test, version-check\]/needs: [vm-test]/'; add "$d"
fails "check 40c: publish does not need version-check" "$d" 'version-check publish:'

case_dir ghrelease
printf '  extra:\n    runs-on: ubuntu-latest\n    needs: [version-check]\n    steps:\n      - uses: softprops/action-gh-release@v2\n' >> "$(rel "$d")"; add "$d"
fails "check 40c: release.yml publishes through action-gh-release" "$d" 'version-check extra: .*publish-release.yml'

case_dir ghcreate
printf '  extra:\n    runs-on: ubuntu-latest\n    needs: [version-check]\n    steps:\n      - run: gh release create "v$V" dist/*\n' >> "$(rel "$d")"; add "$d"
fails "check 40c: release.yml publishes with gh release create" "$d" 'version-check extra: .*publish-release.yml'

case_dir ghview
printf '  extra:\n    runs-on: ubuntu-latest\n    needs: [version-check]\n    steps:\n      - run: gh release view "v$V"\n' >> "$(rel "$d")"; add "$d"
lacks "check 40c: gh release view publishes nothing" "$d" 'version-check extra'

# spec: SKILL.md "Family conventions" check 40d -- no workflow triggers on a pushed tag.
case_dir tagci
printf "name: ci\non:\n  push:\n    tags: ['*']\njobs:\n  t:\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n" > "$d/.github/workflows/ci.yml"; add "$d"
fails "check 40d: ci.yml triggers on a pushed tag" "$d" 'ci.yml triggers on a pushed tag'

case_dir tagsignore
printf "name: ci\non:\n  push:\n    tags-ignore: ['v*']\njobs:\n  t:\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n" > "$d/.github/workflows/ci.yml"; add "$d"
fails "check 40d: ci.yml triggers on tags but those it ignores" "$d" 'ci.yml triggers on a pushed tag'

# spec: scripts/check-family-conventions.sh -- the ordinary gate consumes
#       the typed packaged version decision and still requires the exact publisher binding.
packaged_dir() {
  case_dir "$1"
  sed -n '/^  build:$/,$p' "$(rel "$d")" > "$work/packaged-build"
  cat > "$(rel "$d")" <<'YAML'
name: release
on:
  push:
    branches: [main]
  pull_request:
    branches: [main]
  workflow_dispatch:
    inputs:
      local_release:
        type: boolean
        default: false
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  version-check:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.ver.outputs.version }}
      publish: ${{ steps.ver.outputs.publish }}
      mode: ${{ steps.ver.outputs.mode }}
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        env:
          LOCAL_RELEASE: ${{ inputs.local_release && 'true' || 'false' }}
        run: |
          sh "$SHIPYARD_SCRIPTS/packaged-release-preflight.sh" --root . --product widget \
            --event "$GITHUB_EVENT_NAME" --ref "$GITHUB_REF" --sha "$GITHUB_SHA" \
            --local-release "$LOCAL_RELEASE" --reconcile false >> "$GITHUB_OUTPUT"
  publish:
    needs: [version-check, build]
    if: needs.version-check.outputs.publish == 'yes'
    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
    with:
      version: ${{ needs.version-check.outputs.version }}
      release-mode: ${{ needs.version-check.outputs.mode }}
      product: widget
      artifact: widget
YAML
  awk '{print} /^  build:$/ {print "    runs-on: ubuntu-latest"}' "$work/packaged-build" >> "$(rel "$d")"
  add "$d"
}
packaged_dir typed
passes "check 40: installed packaged release decision" "$d"
packaged_dir detached-output
edit "$d" 's/needs.version-check.outputs.version/needs.version-check.outputs.tag/'; add "$d"
fails "check 40: detached packaged publisher input" "$d" 'does not prove the packaged release decision'
packaged_dir mixed-version
printf '      - run: sh "%s/release-version.sh" --product widget\n' '$SHIPYARD_SCRIPTS' >> "$(rel "$d")"; add "$d"
fails "check 40: mixed packaged and ordinary producers" "$d" 'mixes version producers'
packaged_dir changed-ref
edit "$d" 's/"\$GITHUB_REF"/refs\/heads\/main/'; add "$d"
fails "check 40: packaged decision for an unbound ref" "$d" 'does not prove the packaged release decision'

echo "PASS: check-family-conventions-9 (checks 40-40d)"
