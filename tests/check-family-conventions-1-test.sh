#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"

(cd "$work/ok" && sh "$S" >/dev/null) || { echo "FAIL compliant repo should pass"; exit 1; }

mkdir -p "$work/norel"; (cd "$work/norel" && sh "$S" >/dev/null) || { echo "FAIL: no release.yml at all (shipyard itself) should pass"; exit 1; }

# spec: scripts/policy/explain/automerge-preset-no-repeat.md -- committed preset copies fail even
#       when no release.yml enables the other product-only family checks.
for release in absent yaml; do
  repo="$work/renovate-$release"
  mkdir -p "$repo/.github/workflows"
  git -C "$repo" init -q
  if [ "$release" = yaml ]; then
    printf 'name: release\non: [push]\njobs: {}\n' > "$repo/.github/workflows/release.yaml"
  fi
  printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"ignoreTests":false}\n' > "$repo/.github/renovate.json"
  git -C "$repo" add -A
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm initial
  if message=$(cd "$repo" && sh "$S" 2>&1); then
    echo "FAIL: repeated Renovate preset value must fail with release workflow $release"; exit 1
  fi
  printf '%s\n' "$message" | grep -q '"ignoreTests": false, which repeats the shared preset'

  printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"automerge":true}' > "$repo/.github/renovate.json"
  git -C "$repo" add -A
  if message=$(cd "$repo" && sh "$S" 2>&1); then
    echo "FAIL: repeated shared automerge value passed with release workflow $release"
    exit 1
  fi
  printf '%s\n' "$message" | grep -qF 'automerge'
  printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"ignoreTests":true,"packageRules":[{"automerge":false}],"customManagers":[{"customType":"regex","managerFilePatterns":["/^UPSTREAM_VERSION$/"],"matchStrings":["^(?<currentValue>.+)$"]}]}' > "$repo/.github/renovate.json"
  git -C "$repo" add -A
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm override
  if ! message=$(cd "$repo" && SHIPYARD_REQUIRE_NATIVE_RENOVATE_COUNTER=1 sh "$S" 2>&1); then
    echo "FAIL: true override should pass and skip the product-only checks with release workflow $release: $message"; exit 1
  fi
  for invalid_metadata in \
    '{"extends":["github>Mavergreen/shipyard"]}' \
    '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard-copy"]}'; do
    printf '%s\n' "$invalid_metadata" > "$repo/.github/renovate.json"
    git -C "$repo" add -A
    if message=$(cd "$repo" && sh "$S" 2>&1); then
      echo "FAIL: invalid canonical preset metadata passed with release workflow $release"
      exit 1
    fi
    printf '%s\n' "$message" | grep -qF 'renovate.json needs the canonical schema and shared preset'
  done
  printf '{\n' > "$repo/.github/renovate.json"
  git -C "$repo" add -A
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm malformed
  if message=$(cd "$repo" && sh "$S" 2>&1); then
    echo "FAIL: unreadable Renovate config passed with release workflow $release"; exit 1
  fi
  printf '%s\n' "$message" | grep -q 'cannot read the Renovate config as strict JSON'
done

# spec: scripts/policy/explain/automerge-preset-no-repeat.md -- both ordinary
#       entry paths require an indexed config to remain a regular checkout file.
for config_scope in standalone product; do
  repo="$work/renovate-input-$config_scope"
  if [ "$config_scope" = product ]; then
    mkrepo "$repo"
  else
    mkdir -p "$repo/.github"
    git -C "$repo" init -q
  fi
  external="$work/external-$config_scope.json"
  fixture_only='{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}'
  printf '%s\n' "$fixture_only" > "$repo/.github/renovate.json"
  git -C "$repo" add .github/renovate.json
  git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm original
  mv "$repo/.github/renovate.json" "$external"
  for invalid_input in missing linked replaced-parent; do
    case "$invalid_input" in
      linked) ln -s "$external" "$repo/.github/renovate.json" ;;
      replaced-parent)
        rm "$repo/.github/renovate.json"
        mv "$repo/.github" "$work/external-github-$config_scope"
        cp "$external" "$work/external-github-$config_scope/renovate.json"
        ln -s "$work/external-github-$config_scope" "$repo/.github"
        ;;
    esac
    if message=$(cd "$repo" && sh "$S" 2>&1); then
      echo "FAIL: $config_scope accepted $invalid_input tracked Renovate working input"; exit 1
    fi
    printf '%s\n' "$message" | grep -q 'cannot read the tracked Renovate config as a regular file'
  done
done

# spec: tests/policy-workflow-concurrency-test.sh -- the family gate needs an actual queue proof
#       when the expected tokens are present in reversed, colliding, or unproven expressions.
for shape in reversed-cancellation shared-pr-namespace unknown-group-input queue-max; do
  mkrepo "$work/$shape"
  workflow="$work/$shape/.github/workflows/release.yml"
  case "$shape" in
    reversed-cancellation)
      sed "s|cancel-in-progress: .*|cancel-in-progress: \${{ github.event_name != 'pull_request' }}|" "$workflow" > "$work/variant" ;;
    shared-pr-namespace)
      sed "s|github.run_id|format('refs/pull/{0}/merge', github.run_id)|" "$workflow" > "$work/variant" ;;
    unknown-group-input)
      sed 's|release-[$]|release-${{ vars.QUEUE_PREFIX }}$|' "$workflow" > "$work/variant" ;;
    queue-max)
      awk '/^  cancel-in-progress:/ {print "  queue: max"} {print}' "$workflow" > "$work/variant" ;;
  esac
  mv "$work/variant" "$workflow"
  if message=$(cd "$work/$shape" && sh "$S" 2>&1); then
    echo "FAIL: $shape must fail source-bound release concurrency"; exit 1
  fi
  printf '%s\n' "$message" | grep -qi 'release concurrency'
done

# spec: scripts/policy/explain/renovate-manager-current.md -- both canonical
#       config paths use the same file selector and extraction validator.
for renovate_scope in standalone product; do
  r="$work/manager-$renovate_scope"
  if [ "$renovate_scope" = product ]; then
    mkrepo "$r"
  else
    mkdir -p "$r/.github"
    git -C "$r" init -q
  fi
  for body in \
    '"customManagers":[{"customType":"jsonata","fileMatch":["^UPSTREAM_VERSION$"],"matchStrings":["version"]}]' \
    '"regexManagers":[{"fileM\u0061tch":null}]'; do
    printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],%s}\n' "$body" > "$r/.github/renovate.json"
    git -C "$r" add .github/renovate.json
    if message=$(cd "$r" && sh "$S" 2>&1); then
      echo "FAIL: $renovate_scope config accepted deprecated fileMatch"; exit 1
    fi
    printf '%s\n' "$message" | grep -q 'deprecated fileMatch; use managerFilePatterns'
  done
  for manager in \
    '{"customType":"jsonata"}' \
    '{"customType":"jsonata","managerFilePatterns":[]}' \
    '{"customType":"jsonata","managerFilePatterns":[null]}' \
    '{"customType":"jsonata","managerFilePatterns":["\t"]}'; do
    printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"customManagers":[%s]}\n' "$manager" > "$r/.github/renovate.json"
    git -C "$r" add .github/renovate.json
    if message=$(cd "$r" && sh "$S" 2>&1); then
      echo "FAIL: $renovate_scope custom manager without nonempty file selectors should fail"; exit 1
    fi
    printf '%s\n' "$message" | grep -q 'custom manager needs nonempty managerFilePatterns'
  done
  for selector in '/^UPSTREAM_VERSION$/' 'components/**/version'; do
    printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"customManagers":[{"customType":"jsonata","managerFilePatterns":["%s"],"matchStrings":["version"],"description":"fileMatch is deprecated"}]}\n' "$selector" > "$r/.github/renovate.json"
    git -C "$r" add .github/renovate.json
    if ! message=$(cd "$r" && sh "$S" 2>&1); then
      echo "FAIL: $renovate_scope config with a modern selector and a descriptive mention should pass: $message"; exit 1
    fi
  done
done

mkrepo "$work/c"; grep -v -e '^concurrency:' -e '^  group:' -e '^  cancel-in-progress:' \
  "$work/ok/.github/workflows/release.yml" > "$work/c/.github/workflows/release.yml"
if (cd "$work/c" && sh "$S" >/dev/null 2>&1); then echo "FAIL missing concurrency should fail"; exit 1; fi
(cd "$work/c" && sh "$S" 2>&1 | grep -qi concurrency) || { echo "FAIL should name concurrency"; exit 1; }

# spec: a release.yml whose concurrency group is IDENTICAL for every event cannot keep a
#       publishing run out of a shared group. cancel-in-progress:false protects the RUNNING job
#       and not the QUEUED one -- GitHub keeps only the newest pending run per group -- so a
#       queued dispatch is evicted by the next arrival and its release silently never happens.
#       This must fail.
mkrepo "$work/cr"
python3 - "$work/cr/.github/workflows/release.yml" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}",
            "  group: release-${{ github.ref }}")
s=s.replace("  cancel-in-progress: ${{ github.event_name == 'pull_request' }}",
            "  cancel-in-progress: false")
open(p,'w').write(s)
PY
if (cd "$work/cr" && sh "$S" >/dev/null 2>&1); then echo "FAIL: a single-group concurrency block should fail"; exit 1; fi
(cd "$work/cr" && sh "$S" 2>&1 | grep -qiE 'queued|pending|supersede') || { echo "FAIL: should explain the queued-run eviction"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and the block the family actually ships must pass. Only pull_request supersedes (keyed
#       per ref, so a force-push replaces its own predecessor); a branch push, a tag and a
#       dispatch are each keyed per RUN and alone in their group. Folded across lines, because
#       that is how it is written in the repos.
mkrepo "$work/cok"
python3 - "$work/cok/.github/workflows/release.yml" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}",
            "  group: >-\n"
            "    release-${{ github.event_name == 'pull_request'\n"
            "                && github.ref || github.run_id }}")
open(p,'w').write(s)
PY
(cd "$work/cok" && sh "$S" >/dev/null) || { echo "FAIL: the shipped concurrency block should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and so must the gate reject, by name, the shape this family actually ran until
#       2026-09-09: dispatches herded into one shared literal group with
#       cancel-in-progress:false. It mentions github.event_name, so a check that only asks "does
#       the group distinguish events?" waves it straight through -- yet it is the exact
#       arrangement that evicted a queued run in mavericks-golang.
mkrepo "$work/cold"
python3 - "$work/cold/.github/workflows/release.yml" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}",
            "  group: ${{ github.workflow }}-${{ github.event_name == 'workflow_dispatch' && 'local_release' || github.ref }}")
s=s.replace("  cancel-in-progress: ${{ github.event_name == 'pull_request' }}",
            "  cancel-in-progress: ${{ github.event_name != 'workflow_dispatch' }}")
open(p,'w').write(s)
PY
if (cd "$work/cold" && sh "$S" >/dev/null 2>&1); then echo "FAIL: the old shared-dispatch-group shape should fail"; exit 1; fi
(cd "$work/cold" && sh "$S" 2>&1 | grep -qiE 'run_id|per run|alone') || { echo "FAIL: should say publishing runs must be keyed per run"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a group that IS per-run but still lets a publish be cancelled is only half the rule.
mkrepo "$work/chalf"
python3 - "$work/chalf/.github/workflows/release.yml" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("  cancel-in-progress: ${{ github.event_name == 'pull_request' }}",
            "  cancel-in-progress: true")
open(p,'w').write(s)
PY
if (cd "$work/chalf" && sh "$S" >/dev/null 2>&1); then echo "FAIL: a cancellable publish should fail"; exit 1; fi
(cd "$work/chalf" && sh "$S" 2>&1 | grep -qi 'pull_request') || { echo "FAIL: should say only a pull_request may be cancelled"; exit 1; }

mkrepo "$work/t"; grep -v 'run-repo-tests' "$work/ok/.github/workflows/release.yml" > "$work/t/.github/workflows/release.yml"
if (cd "$work/t" && sh "$S" >/dev/null 2>&1); then echo "FAIL: tests exist but CI never runs them should fail"; exit 1; fi

mkrepo "$work/te"; rm -f "$work/te/tests/a-test.sh"
grep -v 'run-repo-tests' "$work/ok/.github/workflows/release.yml" > "$work/te/.github/workflows/release.yml"
(cd "$work/te" && sh "$S" >/dev/null) || { echo "FAIL: a repo with an EMPTY tests dir is fine, should pass"; exit 1; }

mkrepo "$work/i"; rm -f "$work/i/INGREDIENTS.md"
if (cd "$work/i" && sh "$S" >/dev/null 2>&1); then echo "FAIL missing INGREDIENTS.md should fail"; exit 1; fi

mkrepo "$work/r"
printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"ignoreTests":false}\n' > "$work/r/.github/renovate.json"
if (cd "$work/r" && sh "$S" >/dev/null 2>&1); then echo "FAIL: a Renovate key restating the preset's own value is redundant and should fail"; exit 1; fi
(cd "$work/r" && sh "$S" 2>&1 | grep -qi ignoreTests) || { echo "FAIL should name the key"; exit 1; }

# spec: scripts/check-family-conventions.sh -- but the SAME key with a DIFFERENT value is a deliberate override, not drift. A repo with
#       no build to gate legitimately opts back into blind automerge with ignoreTests:true; the
#       gate must allow it.
mkrepo "$work/r2"
printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"ignoreTests":true}\n' > "$work/r2/.github/renovate.json"
(cd "$work/r2" && sh "$S" >/dev/null) || { echo "FAIL deliberate ignoreTests:true override should pass"; exit 1; }

mkrepo "$work/n"; grep -v 'notes-file' "$work/ok/.github/workflows/release.yml" > "$work/n/.github/workflows/release.yml"
if (cd "$work/n" && sh "$S" >/dev/null 2>&1); then echo "FAIL: a release that publishes no notes should fail"; exit 1; fi

# spec: scripts/check-family-conventions.sh -- an automerge exception must say WHY. The family default is ship-if-green (patch, minor
#       and major alike); a repo restricts automerge only where a bad bump would build fine and
#       be wrong -- the case a green build cannot catch. Unexplained, that is indistinguishable
#       from drift.
mkrepo "$work/am"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"packageRules":[{"matchDepNames":["x"],"matchUpdateTypes":["minor"],"automerge":false}]}' \
  > "$work/am/.github/renovate.json"
if (cd "$work/am" && sh "$S" >/dev/null 2>&1); then echo "FAIL undescribed automerge exception should fail"; exit 1; fi
(cd "$work/am" && sh "$S" 2>&1 | grep -qi 'automerge') || { echo "FAIL should name the automerge rule"; exit 1; }

mkrepo "$work/am2"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"packageRules":[{"description":"A minor bump needs LLVM_BRANCH to follow, which no regex can infer: it would build fine and be wrong.","matchDepNames":["x"],"matchUpdateTypes":["minor"],"automerge":false}]}' \
  > "$work/am2/.github/renovate.json"
(cd "$work/am2" && sh "$S" >/dev/null) || { echo "FAIL: with a reason, the exception should pass"; exit 1; }

mkrepo "$work/am3"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"],"packageRules":[{"matchDepNames":["x"],"allowedVersions":"/^v?[0-9.]+$/"}]}' \
  > "$work/am3/.github/renovate.json"
(cd "$work/am3" && sh "$S" >/dev/null) || { echo "FAIL: a rule that does NOT touch automerge (e.g. allowedVersions) needs no such reason, should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a repo that publishes via the shared workflow satisfies the notes check: the caller has
#       no --notes-file or body_path of its own, because publish-release.yml owns the body (and
#       fails on an empty one, which is stronger than what this check can see).
mkrepo "$work/p" novm
python3 - "$work/p/.github/workflows/release.yml" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace('      - run: sh "$SHIPYARD_SCRIPTS/gen_appcast.sh" --notes-file dist/RELEASE_NOTES.md\n',
            '  publish:\n'
            '    needs: [version-check]\n'
            '    uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1\n'
            '    with: { version: "1.0.0", artifact: pkg }\n')
open(p,'w').write(s)
PY
(cd "$work/p" && sh "$S" >/dev/null) || { echo "FAIL publish-release caller should satisfy the notes check"; exit 1; }

# spec: tests may be run from a DIFFERENT workflow (tailscale runs ctest from ci.yml, not
#       release.yml).
mkrepo "$work/x"; grep -v 'run-repo-tests' "$work/ok/.github/workflows/release.yml" > "$work/x/.github/workflows/release.yml"
printf 'name: CI\njobs:\n  build:\n    steps:\n      - run: shipyard-ctest --preset cross\n' > "$work/x/.github/workflows/ci.yml"
(cd "$work/x" && sh "$S" >/dev/null) || { echo "FAIL tests run from ci.yml should pass"; exit 1; }

# spec: SKILL.md "Versioning" -- VERSION must not be committed. The shipped state lives in tags; a
#       committed VERSION is a second answer to "what version is this?", and it drifts --
#       container-tools built -mavericks.14 from a file that still said .2, which also made its
#       tag-triggered publish path (tag must equal VERSION) unsatisfiable. UPSTREAM_VERSION is the
#       committed input; VERSION is derived from it plus the tags.
mkrepo "$work/v1"
(cd "$work/v1" && sh "$S" >/dev/null) || { echo "FAIL derived-version repo should pass"; exit 1; }

mkrepo "$work/v2"
printf '1.0.0-mavericks.3\n' > "$work/v2/VERSION"
(cd "$work/v2" && git add -f VERSION) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/v2" && sh "$S" 2>&1)"; then echo "FAIL tracked VERSION should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'VERSION' || { echo "FAIL should name VERSION: $out"; exit 1; }

mkrepo "$work/v3"
printf '1.0.0-mavericks.3\n' > "$work/v3/VERSION"
(cd "$work/v3" && sh "$S" >/dev/null) || { echo "FAIL: an untracked VERSION (a build product sitting in the tree) is FINE -- that is the normal state after any local build, and failing on it would make the gate unrunnable on a developer's machine: should pass"; exit 1; }

mkrepo "$work/v4"; rm "$work/v4/UPSTREAM_VERSION"
if out="$(cd "$work/v4" && sh "$S" 2>&1)"; then echo "FAIL: no upstream input at all means nothing can derive a version, so it should say so rather than let CI discover it -- should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'UPSTREAM_VERSION' || { echo "FAIL should name UPSTREAM_VERSION: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a repo whose upstream is DERIVED from its pin (ed25519: the pinned commit's date;
#       tailscale: the upstream's own VERSION.txt) has no committed UPSTREAM_VERSION and must
#       still pass.
mkrepo "$work/v5"; rm "$work/v5/UPSTREAM_VERSION"
mkdir -p "$work/v5/build"; printf '#!/bin/sh\n: > UPSTREAM_VERSION\n' > "$work/v5/build/derive-upstream-version.sh"
(cd "$work/v5" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/v5" && sh "$S" >/dev/null) || { echo "FAIL derived upstream should pass"; exit 1; }

# spec: scripts/policy/rules/upstream-pin.sh -- ordinary default port and counter inputs agree with the strict pin reader.
mkrepo "$work/default-upstream"
pin_repo=$work/default-upstream
upstream_reject() {
  if out=$(cd "$pin_repo" && sh "$S" 2>&1); then
    echo "FAIL: ordinary upstream pin check accepted $1"; exit 1
  fi
  printf '%s\n' "$out" | grep -F "$2" >/dev/null || { printf '%s\n' "$out"; exit 1; }
}
printf 'v1.2.3\n' > "$pin_repo/UPSTREAM_VERSION"
git -C "$pin_repo" add UPSTREAM_VERSION
upstream_reject 'a v-prefixed tracked pin' 'the pin must contain exactly one bare upstream version'
printf '1.2.3\n2.4.6\n' > "$pin_repo/UPSTREAM_VERSION"
upstream_reject 'a dirty multiline pin' 'the pin must contain exactly one bare upstream version'
printf '1.2.3\n\n' > "$pin_repo/UPSTREAM_VERSION"
upstream_reject 'a trailing empty line' 'the pin must contain exactly one bare upstream version'
printf '1.2.3\n' > "$pin_repo/UPSTREAM_VERSION"
(cd "$pin_repo" && sh "$S" >/dev/null) || exit 1
cp "$pin_repo/UPSTREAM_VERSION" "$work/alternate-upstream"
rm "$pin_repo/UPSTREAM_VERSION"
ln -s "$work/alternate-upstream" "$pin_repo/UPSTREAM_VERSION"
upstream_reject 'a working symlink at the tracked pin' 'the tracked upstream pin is unavailable'
rm "$pin_repo/UPSTREAM_VERSION"
printf '1.2.3\n' > "$pin_repo/UPSTREAM_VERSION"
git -C "$pin_repo" rm -q -f --cached UPSTREAM_VERSION
upstream_reject 'a bare but untracked root pin' 'the declared port has no tracked root pin or derivation hook'
printf '#!/bin/sh\n: > UPSTREAM_VERSION\n' > "$pin_repo/build/derive-upstream-version.sh"
git -C "$pin_repo" add build/derive-upstream-version.sh
rm "$pin_repo/UPSTREAM_VERSION"
(cd "$pin_repo" && sh "$S" >/dev/null) || exit 1
printf 'v1.2.3\n' > "$pin_repo/UPSTREAM_VERSION"
(cd "$pin_repo" && sh "$S" >/dev/null) || exit 1
printf '# Inputs\n\n## Versioning\n\n- counter UPSTREAM_VERSION\n' > "$pin_repo/INGREDIENTS.md"
git -C "$pin_repo" add INGREDIENTS.md
upstream_reject 'a counter without a tracked root pin' 'the counter scheme requires a tracked root pin'
printf '1.2.3\n' > "$pin_repo/UPSTREAM_VERSION"
git -C "$pin_repo" add UPSTREAM_VERSION
(cd "$pin_repo" && sh "$S" >/dev/null) || exit 1
printf 'v1.2.3\n' > "$pin_repo/UPSTREAM_VERSION"
printf '# Inputs\n\n## Versioning\n\n- port build/pin\n' > "$pin_repo/INGREDIENTS.md"
printf '1.2.3\n' > "$pin_repo/build/pin"
git -C "$pin_repo" add INGREDIENTS.md build/pin UPSTREAM_VERSION
(cd "$pin_repo" && sh "$S" >/dev/null) || exit 1

# spec: scripts/check-family-conventions.sh -- check 7b fails a repo with a TRACKED lines/ dir --
#       golang, nodejs and clang have all migrated off it (2026-09-22), so a reappearing tracked
#       lines/ means the retired per-line directory shape crept back in, not a legitimate
#       parallel-lines repo. Keeps its root UPSTREAM_VERSION (from mkrepo) so check 7, just above,
#       stays satisfied and this fixture isolates 7b's failure.
mkrepo "$work/v6"
mkdir -p "$work/v6/lines/126"; printf '1.26.5\n' > "$work/v6/lines/126/UPSTREAM_VERSION"
(cd "$work/v6" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/v6" && sh "$S" 2>&1)"; then echo "FAIL: a reappearing tracked lines/ dir should fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'lines/' || { echo "FAIL should name lines/: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and a repo with no lines/ dir at all (the family's
#       current shape, everywhere) must pass. "$work/ok" (built in tests/lib/conventions_fixture.sh) already proves this implicitly; this
#       makes it explicit for check 7b specifically.
mkrepo "$work/v7"
(cd "$work/v7" && sh "$S" >/dev/null) || { echo "FAIL: a repo with no lines/ dir should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- check 7b reads TRACKED files only, the same rule
#       checks 7/17 apply. This family's NFS checkouts collect ignored AppleDouble `._*` files
#       (lines/._126, lines/126/._patches); a migrated checkout that fast-forwards past golang's or
#       clang's lines/-retiring commit has git delete the TRACKED files under lines/ while those
#       ignored siblings stay on disk, leaving a real (but untracked) lines/ directory. That must
#       not fail the gate on an otherwise-migrated repo.
mkrepo "$work/v8"
mkdir -p "$work/v8/lines/126"
printf '._AppleDouble\n' > "$work/v8/lines/126/._patches"     # untracked -- .gitignore below covers it
printf '._*\n' >> "$work/v8/.gitignore"
(cd "$work/v8" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/v8" && sh "$S" >/dev/null) || { echo "FAIL: an untracked (ignored-AppleDouble) lines/ dir should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- `git ls-files -- lines/` (trailing slash) matches
#       only paths INSIDE a lines/ directory, so a tracked plain FILE literally named "lines" is not
#       the retired shape and must pass.
mkrepo "$work/v9"
printf 'not a directory\n' > "$work/v9/lines"
(cd "$work/v9" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/v9" && sh "$S" >/dev/null) || { echo "FAIL: a plain file named 'lines' (not a directory) should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- the check only cares about lines/ AT THE REPO ROOT;
#       a nested sub/lines/ is some other directory's business, not this family convention's.
mkrepo "$work/v10"
mkdir -p "$work/v10/sub/lines/22"; printf '22.1.1\n' > "$work/v10/sub/lines/22/UPSTREAM_VERSION"
(cd "$work/v10" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/v10" && sh "$S" >/dev/null) || { echo "FAIL: a nested sub/lines/ should pass"; exit 1; }

# spec: check 7d is the mirror of 7c: a build OUTPUT dir that is NOT ignored. tailscale's
#       release.yml configures the updater with `cmake -S updater -B build/updater`, a path the
#       shared presets never name -- so nothing tied it to .gitignore, and 7.4MB of CMake output
#       sat in the checkout untracked AND unignored, one `git add -A` from being committed. The
#       gate finds the paths the repo itself names rather than demanding one blessed spelling: ten
#       of fifteen repos spell their ignores differently and all are fine.
mkrepo "$work/bo"
cat >> "$work/bo/.github/workflows/release.yml" <<'YML'
      - run: shipyard-cmake -S updater -B build/updater
YML
if (cd "$work/bo" && sh "$S" >/dev/null 2>&1); then echo "FAIL: an unignored build output dir should fail"; exit 1; fi
(cd "$work/bo" && sh "$S" 2>&1 | grep -q 'build/updater') || { echo "FAIL: should name the unignored path"; exit 1; }

# spec: scripts/check-family-conventions.sh -- ignored, it must pass -- any spelling that actually covers the path is fine.
mkrepo "$work/bok"
cat >> "$work/bok/.github/workflows/release.yml" <<'YML'
      - run: shipyard-cmake -S updater -B build/updater
YML
printf 'build/updater/\n' >> "$work/bok/.gitignore"
(cd "$work/bok" && git add -A >/dev/null 2>&1; sh "$S" >/dev/null) || { echo "FAIL: an ignored build output dir should pass"; exit 1; }


# spec: tests/policy-build-output-ignore-test.sh -- only tracked Git ignore rules can
#       protect a literal local build destination in a fresh checkout.
mkrepo "$work/bo-local"
repo="$work/bo-local"
cat >> "$repo/.github/workflows/release.yml" <<'YML'
      - run: shipyard-cmake -S . -B "build/work area"
YML
git -C "$repo" add .github/workflows/release.yml
for ignore_source in info-exclude config-excludes untracked-nested; do
  case "$ignore_source" in
    info-exclude) printf '/build/work area/\n' > "$repo/.git/info/exclude" ;;
    config-excludes)
      printf '/build/work area/\n' > "$work/local-excludes"
      git -C "$repo" config core.excludesFile "$work/local-excludes"
      ;;
    untracked-nested) printf '/work area/\n' > "$repo/build/.gitignore" ;;
  esac
  if message=$(cd "$repo" && sh "$S" 2>&1); then
    echo "FAIL: $ignore_source satisfied a build output ignore needed by every checkout"; exit 1
  fi
  printf '%s\n' "$message" | grep -q 'build/work area is a build output directory'
  case "$ignore_source" in
    info-exclude) : > "$repo/.git/info/exclude" ;;
    config-excludes) git -C "$repo" config --unset core.excludesFile ;;
    untracked-nested) git -C "$repo" add build/.gitignore ;;
  esac
done
if ! message=$(cd "$repo" && sh "$S" 2>&1); then
  echo "FAIL: a tracked nested ignore should satisfy the build-output gate: $message"; exit 1
fi
printf '!/work area/\n' >> "$repo/build/.gitignore"
if message=$(cd "$repo" && sh "$S" 2>&1); then
  echo 'FAIL: a negated tracked build-output ignore passed'; exit 1
fi
printf '%s\n' "$message" | grep -q 'build/work area is a build output directory'
rm "$repo/build/.gitignore"
if message=$(cd "$repo" && sh "$S" 2>&1); then
  echo 'FAIL: a missing tracked ignore file satisfied the build-output gate'; exit 1
fi
printf '%s\n' "$message" | grep -q 'could not inspect literal CMake build directories or tracked Git ignore rules'

# spec: scripts/check-family-conventions.sh -- a build that already leaves the tree needs no ignore at all -- that is the point of
#       leaving it.
mkrepo "$work/boo"
cat >> "$work/boo/.github/workflows/release.yml" <<'YML'
      - run: shipyard-cmake -S . -B "$RUNNER_TEMP/b"
      - run: shipyard-cmake -S . -B /tmp/build
YML
(cd "$work/boo" && git add -A >/dev/null 2>&1; sh "$S" >/dev/null) || { echo "FAIL: an out-of-tree build dir needs no ignore"; exit 1; }

# spec: scripts/check-family-conventions.sh -- `grep -B 3` is not a build directory. The gate reads only cmake's -B, or it invents
#       failures.
mkrepo "$work/bgrep"
cat >> "$work/bgrep/.github/workflows/release.yml" <<'YML'
      - run: grep -B 3 pattern file
YML
(cd "$work/bgrep" && git add -A >/dev/null 2>&1; sh "$S" >/dev/null) || { echo "FAIL: grep -B must not be read as a build dir"; exit 1; }

# spec: scripts/check-family-conventions.sh -- a committed CMakePresets.json names binaryDirs too; those are build output just the same.
mkrepo "$work/bpre"
printf '{"version":6,"configurePresets":[{"name":"n","binaryDir":"${sourceDir}/build-native"}]}\n' \
  > "$work/bpre/CMakePresets.json"
if (cd "$work/bpre" && git add -A >/dev/null 2>&1; sh "$S" >/dev/null 2>&1); then echo "FAIL: an unignored preset binaryDir should fail"; exit 1; fi
(cd "$work/bpre" && sh "$S" 2>&1 | grep -q 'build-native') || { echo "FAIL: should name the preset binaryDir"; exit 1; }

# spec: scripts/policy/build-output-reader.sh -- the ordinary build-output inventory selects the same tracked preset and workflow sources.
mkrepo "$work/bo-source-scope"
repo="$work/bo-source-scope"
printf '/CMakeUserPresets.json\n' >> "$repo/.gitignore"
cat > "$repo/CMakePresets.json" <<'JSON'
{"version":6,"configurePresets":[{"name":"scratch","binaryDir":"${sourceDir}/preset-witness"}]}
JSON
cat > "$repo/.github/workflows/troubleshooting.yml" <<'YML'
on: workflow_dispatch
jobs:
  trial:
    runs-on: ubuntu-latest
    steps:
      - run: shipyard-cmake -S . -B build/workflow-witness
YML
if ! message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo "FAIL: untracked build sources must not make Check 7d fail: $message"
  exit 1
fi
git -C "$repo" add .github/workflows/troubleshooting.yml
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: staging the workflow must expose its build output'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'build/workflow-witness is a build output directory' >/dev/null
if printf '%s\n' "$message" | grep -F 'preset-witness is a build output directory' >/dev/null;then
  echo 'FAIL: the untracked preset must remain outside build-output inspection'
  exit 1
fi
git -C "$repo" add CMakePresets.json
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: staging both sources must expose the two build outputs'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'build/workflow-witness is a build output directory' >/dev/null
printf '%s\n' "$message" | grep -F 'preset-witness is a build output directory' >/dev/null
printf '/build/workflow-witness/\n/preset-witness/\n' >> "$repo/.gitignore"
(cd "$repo" && sh "$S" >/dev/null) \
  || { echo 'FAIL: both tracked outputs have corresponding tracked ignore rules';exit 1; }

rm "$repo/CMakePresets.json"
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: a disappeared tracked preset must block its build-output inspection'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'could not inspect literal CMake build directories or tracked Git ignore rules' >/dev/null

# spec: scripts/policy/build-output-reader.sh -- resolve destinations after a literal cd and direct CMake chain.
mkrepo "$work/bo-cwd"
repo="$work/bo-cwd"
printf '/out/\n/stage/out/\n' >> "$repo/.gitignore"
printf '#!/bin/sh\ncd build && shipyard-cmake -S .. -B out\n' > "$repo/build/configure.sh"
cat > "$repo/.github/workflows/build-directory.yml" <<'YML'
on: workflow_dispatch
jobs:
  configure:
    runs-on: ubuntu-latest
    steps:
      - working-directory: stage
        run: cd 'nested dir' && shipyard-cmake -S ../.. -B out
YML
git -C "$repo" add .github/workflows/build-directory.yml build/configure.sh
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: ignoring the old cwd must not hide the literal cd destinations'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'build/out is a build output directory' >/dev/null
printf '%s\n' "$message" | grep -F 'stage/nested dir/out is a build output directory' >/dev/null
printf '/build/out/\n/stage/nested dir/out/\n' >> "$repo/.gitignore"
(cd "$repo" && sh "$S" >/dev/null) \
  || { echo 'FAIL: the actual paths after the literal cd must accept their tracked ignores';exit 1; }

# spec: scripts/policy/build-output-reader.sh -- tracked shell names are literal operands while output paths stay relative to the checkout.
mkrepo "$work/bo-operands"
repo="$work/bo-operands"
printf '#!/bin/sh\nshipyard-cmake -S . -B build/dash-witness\n' > "$repo/-fetch.sh"
printf '#!/bin/sh\nshipyard-cmake -S . -B "build/assignment witness"\n' > "$repo/source=configure.sh"
printf '#!/bin/sh\nshipyard-cmake -S . -B ignored-by-source-scope\n' > "$repo/untracked-build.sh"
git -C "$repo" add -- -fetch.sh source=configure.sh
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: tracked dash and assignment-like scripts must expose their unignored build paths'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'build/dash-witness is a build output directory' >/dev/null ||
  { printf '%s\n' "$message";exit 1; }
printf '%s\n' "$message" | grep -F 'build/assignment witness is a build output directory' >/dev/null ||
  { printf '%s\n' "$message";exit 1; }
printf '/build/dash-witness/\n/build/assignment witness/\n' >> "$repo/.gitignore"
git -C "$repo" add .gitignore
(cd "$repo" && sh "$S" >/dev/null) ||
  { echo 'FAIL: both tracked build paths are ignored and the untracked script is outside the check';exit 1; }

# spec: scripts/check-family-conventions.sh -- Git's display quoting must not hide tracked UTF-8 shell inputs.
mkrepo "$work/bo-utf8"
repo="$work/bo-utf8"
utf_shell=$(printf 'build/configure e\314\201.sh')
printf '#!/bin/sh\nshipyard-cmake -S . -B build/utf8-witness\n' > "$repo/$utf_shell"
git -C "$repo" config core.precomposeunicode false
git -C "$repo" config core.quotePath true
git -C "$repo" add -- "$utf_shell"
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: a tracked UTF-8 script must expose its unignored build destination'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'build/utf8-witness is a build output directory' >/dev/null ||
  { printf '%s\n' "$message";exit 1; }
printf '/build/utf8-witness/\n' >> "$repo/.gitignore"
git -C "$repo" add .gitignore
(cd "$repo" && sh "$S" >/dev/null) ||
  { echo 'FAIL: the tracked ignore covers the build destination in UTF-8 source';exit 1; }

quoted_shell='build/configure "fixture".sh'
printf '#!/bin/sh\nshipyard-cmake -S . -B build/quoted-witness\n' > "$repo/$quoted_shell"
git -C "$repo" add -- "$quoted_shell"
if message="$(cd "$repo" && sh "$S" 2>&1)";then
  echo 'FAIL: a tracked Git-escaped source name must not be skipped'
  exit 1
fi
printf '%s\n' "$message" | grep -F 'could not inspect literal CMake build directories' >/dev/null ||
  { printf '%s\n' "$message";exit 1; }

# spec: check 7d, the way it actually runs -- family-conventions.yml checks shipyard out to
#       .shipyard/ INSIDE the consumer's workspace and runs the gate from there. A sweep of "*.sh"
#       therefore reads the gate's OWN source -- whose comments explain the rule using
#       `cmake -S updater -B build/updater` and `cmake ... -B <dir>` as examples. The first draft
#       reported those as unignored build directories and turned every consumer's conventions run
#       red. Vendored shipyard is not this repo's build.
mkrepo "$work/bvend"
mkdir -p "$work/bvend/.shipyard/scripts"
cat > "$work/bvend/.shipyard/scripts/check-family-conventions.sh" <<'SH'
#!/bin/sh
# tailscale configured the updater with `cmake -S updater -B build/updater` -- a path the shared
# presets do not name -- so nothing tied it to .gitignore. Every `cmake ... -B <dir>` counts.
SH
(cd "$work/bvend" && git add -A >/dev/null 2>&1; sh "$S" >/dev/null) || { echo "FAIL: a vendored .shipyard/ must not be read as this repo's build"; exit 1; }

# spec: scripts/check-family-conventions.sh -- and a COMMENT in the repo's own shell that merely mentions a cmake command line is prose,
#       not a build. Only a line that actually runs cmake names a directory.
mkrepo "$work/bcomment"
cat > "$work/bcomment/note.sh" <<'SH'
#!/bin/sh
# Historically we ran cmake -S . -B legacy-build here; see the notes for why we stopped.
printf '%s\n' 'To configure, run cmake -S . -B printed'
exit 0
SH
cat >> "$work/bcomment/.github/workflows/release.yml" <<'YML'
      - name: Information about cmake -S . -B narrative
        run: printf '%s\n' 'Example only'
YML
(cd "$work/bcomment" && git add -A >/dev/null 2>&1; sh "$S" >/dev/null) || { echo "FAIL: a CMake example in commentary is not a build dir"; exit 1; }

# spec: check 7d must read only what the repo COMMITS. An earlier draft swept the worktree with
#       `find`, so it also read build output and the AppleDouble `._*.sh` files an NFS checkout
#       collects -- 65 .sh swept against 58 tracked in shipyard itself. BSD sed aborts on their
#       binary content ("RE error: illegal byte sequence"), which truncates the candidate stream
#       mid-pipe: the check then silently stops looking, and an unignored build dir later in the
#       sweep goes unreported. Tracked files only.
mkrepo "$work/buntracked"
printf '#!/bin/sh\nshipyard-cmake -S . -B never-committed-build\n' > "$work/buntracked/stray.sh"
printf 'binary-\000-junk\n' > "$work/buntracked/._decoy.sh"
(cd "$work/buntracked" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: an UNTRACKED .sh must not be scanned as this repo's build"; exit 1; }
(cd "$work/buntracked" && sh "$S" 2>&1 | grep -qi 'illegal byte sequence') && { echo "FAIL: a binary ._*.sh must not reach sed"; exit 1; }

# spec: scripts/check-family-conventions.sh -- but once committed, the very same file counts.
(cd "$work/buntracked" && git add stray.sh >/dev/null 2>&1) || exit 1
if (cd "$work/buntracked" && sh "$S" >/dev/null 2>&1); then echo "FAIL: a COMMITTED build script's dir must be required to be ignored"; exit 1; fi
(cd "$work/buntracked" && sh "$S" 2>&1 | grep -q 'never-committed-build') || { echo "FAIL: should name the tracked script's build dir"; exit 1; }

# spec: scripts/check-family-conventions.sh -- workflow YAML must parse with DUPLICATE KEYS REJECTED. A second `with:` on one step is
#       valid YAML (last key wins) and ordinary parsers accept it, but GitHub refuses to run the
#       workflow: the run shows up named after the file path, "likely failed because of a
#       workflow file issue", with no step logs at all. swift-runtime shipped exactly that.
mkrepo "$work/y1"
awk '{print} /^    steps:$/ && !d {print "      - uses: actions/checkout@v7"; print "        with:"; print "          fetch-depth: 0"; print "        with:"; print "          fetch-depth: 1"; d=1}' \
  "$work/ok/.github/workflows/release.yml" > "$work/y1/.github/workflows/release.yml"
if out="$(cd "$work/y1" && sh "$S" 2>&1)"; then echo "FAIL duplicate key should fail"; exit 1; fi
printf '%s\n' "$out" | grep -qi 'duplicate' || { echo "FAIL should say duplicate: $out"; exit 1; }

mkrepo "$work/y2"
printf 'name: x\non: [push]\njobs:\n  a:\n   steps:\n  - bad indent\n' > "$work/y2/.github/workflows/broken.yml"
if out="$(cd "$work/y2" && sh "$S" 2>&1)"; then echo "FAIL: malformed YAML should fail too, naming the file"; exit 1; fi
printf '%s\n' "$out" | grep -q 'broken.yml' || { echo "FAIL should name the file: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh -- workflow syntax uses the native model;
#       an unrelated broken Python YAML installation cannot disable that check.
mkrepo "$work/y3"
noyaml="$work/noyaml"; mkdir -p "$noyaml"
printf 'raise ImportError("No module named yaml")\n' > "$noyaml/yaml.py"
if ! out="$(cd "$work/y3" && PYTHONPATH="$noyaml" sh "$S" 2>&1)"; then
  echo "FAIL native workflow parsing must not require PyYAML: $out"; exit 1
fi
# spec: scripts/check-family-conventions.sh check 40d -- the legacy check forbids explicit pushed-tag filters without PyYAML.
printf 'name: broad\non: [push]\n# tags: [v1]\njobs: {}\n' > "$work/y3/.github/workflows/legacy-push.yml"
printf 'name: paths\non:\n  push:\n    paths: [README.md]\njobs: {}\n' > "$work/y3/.github/workflows/legacy-paths.yml"
if ! out="$(cd "$work/y3" && PYTHONPATH="$noyaml" sh "$S" 2>&1)"; then
  echo "FAIL legacy check 40d should still accept pushes without an explicit tag filter: $out"; exit 1
fi
printf 'name: tags\non:\n  push:\n    tags: [v1]\njobs: {}\n' > "$work/y3/.github/workflows/tag-filter.yaml"
if out="$(cd "$work/y3" && PYTHONPATH="$noyaml" sh "$S" 2>&1)"; then
  echo "FAIL check 40d should reject explicit tag filters without PyYAML"; exit 1
fi
printf '%s\n' "$out" | grep -q 'tag-filter.yaml triggers on a pushed tag' || { echo "FAIL missing native tag filter diagnostic: $out"; exit 1; }
rm "$work/y3/.github/workflows/tag-filter.yaml"
# spec: scripts/policy/workflow/model.sh -- Deleting the trusted reader must fail closed rather than silently omit syntax checks.
copy_conventions_source "$work/missing-reader"
sc="$work/missing-reader/scripts"
rm "$sc/policy/workflow/model.sh"
if out="$(cd "$work/y3" && sh "$sc/check-family-conventions.sh" 2>&1)";then
 echo "FAIL missing native reader must fail";exit 1
fi
printf '%s\n' "$out" | grep -qi 'workflow.*reader' || { echo "FAIL missing reader diagnostic: $out";exit 1; }

# spec: scripts/check-family-conventions.sh -- the 10.9-portability lint runs as part of this gate, so every consumer gets it from the
#       @v1 they already pin. Asserted HERE and not only in shell-portability-test.sh because the
#       wiring is the part that can rot: check-shell-portability.sh could keep passing its own
#       tests while this gate quietly stopped calling it, and nothing would go red.
mkrepo "$work/p1"
printf '#!/bin/sh\nd="$(mktemp -d)"\n' > "$work/p1/tool.sh"  # portability-ok: fixture must contain the violation
(cd "$work/p1" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/p1" && sh "$S" 2>&1)"; then echo "FAIL a 10.9-unportable script should fail the gate"; exit 1; fi
printf '%s\n' "$out" | grep -q 'tool.sh:2' || { echo "FAIL should name file:line: $out"; exit 1; }

# spec: scripts/check-shell-portability.sh -- ordinary Check 10 preserves the literal tracked path.
mv "$work/p1/tool.sh" "$work/p1/--tool.sh"
git -C "$work/p1" add -A
if out="$(cd "$work/p1" && sh "$S" </dev/null 2>&1)"; then
  echo 'FAIL: a 10.9-unportable script at an option-like path must fail the gate'; exit 1
fi
printf '%s\n' "$out" | grep -F 'check-shell-portability: --tool.sh:2 uses' >/dev/null \
  || { echo "FAIL: Check 10 should identify the option-like path: $out"; exit 1; }

# spec: SKILL.md "Renovate & automerge" -- every build ingredient must be able to auto-update. An
#       ingredient nobody tracks is one that silently goes stale: swift-runtime's swift-toolchain
#       pin sat at 6.3.3-mavericks.1 while that repo shipped .3, because updating it meant a human
#       fetching and pasting two SHA256s. Wiring a Renovate customManager is the doctrine; a
#       genuine exception (no datasource exists at all) must SAY so.
mkrepo "$work/r1"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n| I | Pinned in | Renovate | On a bump |\n|---|---|---|---|\n| Go | `x` | ✅ github-releases | repackage |\n' \
  > "$work/r1/INGREDIENTS.md"
(cd "$work/r1" && sh "$S" >/dev/null) || { echo "FAIL tracked ingredient should pass"; exit 1; }

echo "PASS: check-family-conventions-1"
