#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"
python3 -c 'import yaml' 2>/dev/null || { echo "SKIP: needs a python3 with PyYAML"; exit 77; }

REPO=Mavergreen/ed25519
sc="$work/sc"; cp -R "$here/../scripts" "$sc"; rm -f "$sc/conventions-grandfathered"
mkdir -p "$work/components" && cp -R "$here/../components/fleet" "$work/components/"
S2="$sc/check-family-conventions.sh"
grandfather() { printf '%s\n' "$@" | sort > "$sc/conventions-grandfathered"; }
gate() {  # $1 = dir
  (cd "$1" && GITHUB_REPOSITORY="$REPO" sh "$S2" 2>&1)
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
mkrepo8() { mkrepo "$@"; printf '# Build ingredients\n\n## Versioning\n\n- port\n' > "$1/INGREDIENTS.md"; }

# spec: SKILL.md "Family conventions" check 39 -- modern-smoke runs only in a run that will publish:
#       its if: carries every condition of the publish job's if: (status functions aside), at top
#       level, so a push, a PR or a branch run skips it.
DECIDE="needs.vm-test.outputs.publish == 'yes'"
sm() {  # $1 = label, $2 = modern-smoke's if: (empty: none), $3 = publish's if: (empty: none), $4 = reusable: publish calls publish-release.yml as job ship
  d="$work/sm-$1"; mkrepo8 "$d"
  printf '\n## Conformance deviations\n\n- arm64:usr/local/mavergreen/w/bin/*: developers on Apple Silicon run w to build Mavericks artifacts\n- macos-runner:release.yml:modern-smoke: the arm64 slice runs only on Apple Silicon, exit when a Linux host can run it\n' >> "$d/INGREDIENTS.md"
  awk -v pif="$3" -v how="${4:-}" '
    $0 == "  publish:" { skip = 4
      if (how == "reusable") { print "  ship:"; print "    needs: [vm-test, version-check, modern-smoke]"; if (pif != "") print "    if: " pif
                               print "    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1" }
      else { print; print "    needs: [vm-test, version-check, modern-smoke]"; if (pif != "") print "    if: " pif
             print "    runs-on: ubuntu-latest"; print "    steps:"; print "      - run: echo published" }
      next }
    skip > 0 { skip--; next }
    { print }' "$d/.github/workflows/release.yml" > "$d/r.yml"
  mv "$d/r.yml" "$d/.github/workflows/release.yml"
  { printf '  modern-smoke:\n    needs: [vm-test, version-check]\n'
    [ -z "$2" ] || printf '    if: %s\n' "$2"
    printf '    runs-on: macos-26\n    steps:\n      - run: true\n'
  } >> "$d/.github/workflows/release.yml"
  add "$d"
}
sm same "$DECIDE" "$DECIDE"
passes "check 39: modern-smoke gated on publish's own condition" "$work/sm-same"
sm none '' "$DECIDE"
fails "check 39: an ungated modern-smoke" "$work/sm-none" 'smoke-gate release.yml:modern-smoke'
fails "check 39: the message names publish's condition" "$work/sm-none" "$DECIDE"
sm wrapped "\${{ $DECIDE }}" "$DECIDE"
passes "check 39: the \${{ }} spelling is the same condition" "$work/sm-wrapped"
sm status "success() && ($DECIDE)" "always() && $DECIDE"
passes "check 39: status functions on either side do not count" "$work/sm-status"
sm other "github.event_name == 'workflow_dispatch'" "$DECIDE"
fails "check 39: a condition of its own" "$work/sm-other" 'smoke-gate release.yml:modern-smoke'
sm wider "$DECIDE || github.event_name == 'push'" "$DECIDE"
fails "check 39: a disjunction that also runs on a push" "$work/sm-wider" 'smoke-gate release.yml:modern-smoke'
sm narrower "$DECIDE && github.ref == 'refs/heads/main'" "$DECIDE"
passes "check 39: a narrower condition still runs only when publishing" "$work/sm-narrower"
sm partial "$DECIDE" "$DECIDE && github.repository_owner == 'Mavergreen'"
fails "check 39: every conjunct of publish's condition" "$work/sm-partial" 'smoke-gate release.yml:modern-smoke'
sm nopubif "$DECIDE" ''
fails "check 39: a publish job with no if: gives modern-smoke nothing to share" "$work/sm-nopubif" 'smoke-gate release.yml:modern-smoke: the publish job (publish) has no if:'
sm reusable '' "$DECIDE" reusable
command grep -q 'publish-release.yml' "$work/sm-reusable/.github/workflows/release.yml" || { echo "FAIL: the fixture did not call publish-release.yml"; exit 1; }
fails "check 39: the job calling publish-release.yml is the publish job" "$work/sm-reusable" 'publish job (ship)'
sm reusableok "$DECIDE" "$DECIDE" reusable
passes "check 39: gated on the condition of the job calling publish-release.yml" "$work/sm-reusableok"

mkrepo8 "$work/sm-nojob"
passes "check 39: no modern-smoke job" "$work/sm-nojob"

grandfather "smoke-gate ed25519 release.yml:modern-smoke"
passes "check 39: a grandfathered modern-smoke" "$work/sm-none"
grandfather "smoke-gate other-repo release.yml:modern-smoke"
fails "check 39: another repo's grandfathered line" "$work/sm-none" 'smoke-gate release.yml:modern-smoke'
grandfather "modern-smoke ed25519 release.yml:modern-smoke"
fails "check 39: check 37's grandfathered line does not excuse it" "$work/sm-none" 'smoke-gate release.yml:modern-smoke'
grandfather

echo "PASS: check-family-conventions-8"
