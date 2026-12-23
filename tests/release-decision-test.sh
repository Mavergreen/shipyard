#!/bin/sh
# platform: host-agnostic
# spec: scripts/release-decision.sh -- QUEUE 230: the one publish decision a version-check makes, on push and on
#       dispatch alike, so that a change has exactly one publisher
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/release-decision.sh"
SCR="$here/../scripts"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/release-decision-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
TAB="$(printf '\t')"
# platform: Actions sets these for the run executing this test; a case sets them itself or not at all
unset GITHUB_TRIGGERING_ACTOR GITHUB_ACTOR LOCAL_RELEASE
R="$w/r"; mkdir -p "$R" && cd "$R"
git init -q -b main .; git config user.email t@example.com; git config user.name tester
mkdir -p build components/foo tests docs
printf '1.2\n' > UPSTREAM_VERSION; printf '1\n' > components/foo/version; printf 'echo\n' > build/b.sh
cat > INGREDIENTS.md <<'MD'
# x

## Versioning

- port

## Declared state

- upstream: UPSTREAM_VERSION
- foo: components/foo/version

## Conformance deviations

- self-upstream-exclude:docs/**: prose, which ships nothing
MD
git add -A; git commit -qm base; git tag 1.2-mavericks.1
RELEASES="1.2-mavericks.1${TAB}$(sh "$SCR/release-state.sh")"

change() { printf '%s\n' "$2" >> "$1"; git add -A; git commit -qm "$1"; }
decide() {  # $1 = event, $2 = ref; LOCAL_RELEASE from the environment
  GITHUB_EVENT_NAME="$1" GITHUB_REF="$2" MAVERICKS_RELEASES="$RELEASES" sh "$S" --product x 2>"$w/err"
}
want() {  # $1 = what it proves, $2 = expected output (lines joined by spaces); event and ref follow
  _why="$1"; _want="$2"; shift 2
  _got="$(decide "$@" | tr '\n' ' ' | sed 's/ $//')" || { echo "FAIL: $_why: exited non-zero"; cat "$w/err"; exit 1; }
  [ "$_got" = "$_want" ] || { echo "FAIL: $_why"; echo "    want: $_want"; echo "    got:  $_got"; cat "$w/err"; exit 1; }
  echo "PASS $_why"
}

want "a push changing nothing since the release publishes nothing" \
  "version=1.2-mavericks.1 publish=no mode=auto reason=SKIP=already-released/1.2-mavericks.1" push refs/heads/main
change tests/t.sh x; change docs/d.md x; change README.md x
want "tests, top-level prose and a declared self-upstream-exclude are not a release" \
  "version=1.2-mavericks.1 publish=no mode=auto reason=SKIP=already-released/1.2-mavericks.1" push refs/heads/main
change components/foo/version 2
want "an ingredient bump publishes N+1 from the push run itself" \
  "version=1.2-mavericks.2 publish=yes mode=local reason=PUBLISH" push refs/heads/main
want "a dispatch on main decides the same way" \
  "version=1.2-mavericks.2 publish=yes mode=local reason=PUBLISH" workflow_dispatch refs/heads/main
want "a push to another branch never publishes" \
  "version=1.2-mavericks.1 publish=no mode=auto reason=not-main" push refs/heads/try-a-thing

git tag 1.2-mavericks.2; RELEASES="1.2-mavericks.2${TAB}$(sh "$SCR/release-state.sh")
$RELEASES"
want "the next push after that release, same state: back-to-back merges publish once" \
  "version=1.2-mavericks.2 publish=no mode=auto reason=SKIP=already-released/1.2-mavericks.2" push refs/heads/main
# spec: SKILL.md "A release is a declared state, not an event" -- reconcile's local_release dispatch is gated: it
#       publishes only what is still missing when it runs, so racing the push that already published cuts nothing
GITHUB_TRIGGERING_ACTOR='github-actions[bot]' LOCAL_RELEASE=true; export GITHUB_TRIGGERING_ACTOR LOCAL_RELEASE
want "a bot's local_release dispatch (reconcile) publishes nothing a release already carries" \
  "version=1.2-mavericks.3 publish=no mode=local reason=SKIP=already-released/1.2-mavericks.2" workflow_dispatch refs/heads/main
unset GITHUB_TRIGGERING_ACTOR LOCAL_RELEASE
change build/b.sh 'echo 2'
want "own code changed since the release publishes N+1 (QUEUE 232)" \
  "version=1.2-mavericks.3 publish=yes mode=local reason=PUBLISH=own-code/build/b.sh" push refs/heads/main

LOCAL_RELEASE=true; export LOCAL_RELEASE
want "an explicit local_release dispatch publishes N+1" \
  "version=1.2-mavericks.3 publish=yes mode=local reason=local-release" workflow_dispatch refs/heads/main
GITHUB_TRIGGERING_ACTOR='github-actions[bot]'; export GITHUB_TRIGGERING_ACTOR
want "a bot's local_release dispatch publishes what is missing" \
  "version=1.2-mavericks.3 publish=yes mode=local reason=PUBLISH=own-code/build/b.sh" workflow_dispatch refs/heads/main
unset GITHUB_TRIGGERING_ACTOR LOCAL_RELEASE

git tag 1.2-mavericks.3
change UPSTREAM_VERSION 1.3; printf '1.3\n' > UPSTREAM_VERSION; git add -A; git commit -qm upstream
want "a new upstream publishes N=1, in auto mode" \
  "version=1.3-mavericks.1 publish=yes mode=auto reason=new-version" push refs/heads/main

# spec: scripts/release-hold.sh -- QUEUE 245: a declared hold stops every automatic publisher (push, reconcile's
#       bot dispatch); only a person's local_release dispatch overrides it, and lifting it is a commit
git tag 1.3-mavericks.1; RELEASES="1.3-mavericks.1${TAB}$(sh "$SCR/release-state.sh")
$RELEASES"
change build/b.sh 'echo 3'
printf '\n- hold: 1.3 crashes ZGC at start; until the fix lands\n' >> INGREDIENTS.md; git add -A; git commit -qm hold
want "a held product's push publishes nothing, even with own code changed" \
  "version=1.3-mavericks.1 publish=no mode=auto reason=SKIP=held" push refs/heads/main
GITHUB_TRIGGERING_ACTOR='github-actions[bot]' GITHUB_ACTOR=a-maintainer LOCAL_RELEASE=true
export GITHUB_TRIGGERING_ACTOR GITHUB_ACTOR LOCAL_RELEASE
want "a bot's local_release dispatch (reconcile, a retry) does not override a hold" \
  "version=1.3-mavericks.2 publish=no mode=local reason=SKIP=held" workflow_dispatch refs/heads/main
# spec: scripts/retry-of-cut.sh -- QUEUE 360: a runner-loss retry of a person's cut finishes it under the hold, but
#       only when retry-of-cut.sh vouches for the run its retry_of names; every refusal keeps the hold
mkdir -p "$w/r360"
printf '%s\n' '#!/bin/sh' 'case "$2" in' \
  '  */actions/runs/7) cat "$R360/run" ;;' '  */actions/runs/7/jobs) echo 71 ;;' \
  '  */check-runs/71/annotations) printf "release decision\tversion=1.3-mavericks.2 publish=yes mode=local reason=local-release-over-hold \n" ;;' \
  '  *) exit 1 ;;' 'esac' > "$w/r360/gh"
chmod +x "$w/r360/gh"
R360="$w/r360"; MAVERICKS_GH="$w/r360/gh"; GITHUB_SHA="$(git rev-parse HEAD)"
GITHUB_WORKFLOW_REF="Mavergreen/x/.github/workflows/release.yml@refs/heads/main"
export R360 MAVERICKS_GH GITHUB_SHA GITHUB_WORKFLOW_REF
printf 'workflow_dispatch\ta-maintainer\t%s\t.github/workflows/release.yml\n' "$GITHUB_SHA" > "$w/r360/run"
RETRY_OF=7; export RETRY_OF
want "a bot's retry of a person's cut, vouched for, finishes it under the hold" \
  "version=1.3-mavericks.2 publish=yes mode=local reason=retry-of-cut/7" workflow_dispatch refs/heads/main
printf 'workflow_dispatch\tgithub-actions[bot]\t%s\t.github/workflows/release.yml\n' "$GITHUB_SHA" > "$w/r360/run"
want "a bot's retry of a bot's dispatch stays held" \
  "version=1.3-mavericks.2 publish=no mode=local reason=SKIP=held" workflow_dispatch refs/heads/main
grep -qF "retry_of 7 keeps the hold: run 7 was dispatched by github-actions[bot], not a person" "$w/err" \
  || { echo "FAIL: a refused retry_of does not say why"; cat "$w/err"; exit 1; }
echo "PASS and says why"
RETRY_OF=8; export RETRY_OF
want "a retry_of that cannot be read stays held" \
  "version=1.3-mavericks.2 publish=no mode=local reason=SKIP=held" workflow_dispatch refs/heads/main
printf 'workflow_dispatch\ta-maintainer\t%s\t.github/workflows/release.yml\n' "$GITHUB_SHA" > "$w/r360/run"
RETRY_OF=7; export RETRY_OF
want "a retry_of never lifts the hold for a push" \
  "version=1.3-mavericks.1 publish=no mode=auto reason=SKIP=held" push refs/heads/main
unset RETRY_OF MAVERICKS_GH R360 GITHUB_SHA GITHUB_WORKFLOW_REF
GITHUB_TRIGGERING_ACTOR=a-maintainer; export GITHUB_TRIGGERING_ACTOR
want "a person's local_release dispatch overrides a hold" \
  "version=1.3-mavericks.2 publish=yes mode=local reason=local-release-over-hold" workflow_dispatch refs/heads/main
unset GITHUB_TRIGGERING_ACTOR GITHUB_ACTOR LOCAL_RELEASE
out="$(sh "$SCR/release-hold.sh" --root .)" || { echo "FAIL: release-hold.sh must exit 0 when held"; exit 1; }
[ "$out" = "1.3 crashes ZGC at start; until the fix lands" ] || { echo "FAIL: release-hold.sh prints the reason: got '$out'"; exit 1; }
echo "PASS release-hold.sh prints the reason"
sed -i.bak '/^- hold:/d' INGREDIENTS.md; rm -f INGREDIENTS.md.bak; git add -A; git commit -qm lift
if sh "$SCR/release-hold.sh" --root . > /dev/null; then echo "FAIL: release-hold.sh must exit 1 with no hold"; exit 1; fi
want "lifting the hold is a commit, and the next push publishes" \
  "version=1.3-mavericks.2 publish=yes mode=local reason=PUBLISH=own-code/build/b.sh" push refs/heads/main

# spec: scripts/release-decision.sh -- under self-upstream-date (and counter) the auto version is never a tag
#       before it publishes, so "not a tag yet" says nothing there; the state and own code decide
D="$w/d"; mkdir -p "$D" && cd "$D"
git init -q -b main .; git config user.email t@example.com; git config user.name tester
mkdir -p build components/foo; printf '1\n' > components/foo/version; printf 'echo\n' > build/b.sh
printf '2026.1\n' > UPSTREAM_VERSION
cat > INGREDIENTS.md <<'MD'
# d

## Versioning

- self-upstream-date

## Declared state

- upstream: UPSTREAM_VERSION
- foo: components/foo/version
MD
export GIT_AUTHOR_DATE='2026-12-01T12:00:00Z' GIT_COMMITTER_DATE='2026-12-01T12:00:00Z'
git add -A; git commit -qm base
v1="$(sh "$SCR/release-version.sh" --product d --mode auto 2>/dev/null)"; git tag "$v1"
RELEASES="$v1${TAB}$(sh "$SCR/release-state.sh")"
export GIT_AUTHOR_DATE='2026-12-02T12:00:00Z' GIT_COMMITTER_DATE='2026-12-02T12:00:00Z'
change README.md x
want "self-upstream-date: a push changing nothing that ships publishes nothing" \
  "version=$(sh "$SCR/release-version.sh" --product d --mode auto 2>/dev/null) publish=no mode=auto reason=SKIP=already-released/$v1" push refs/heads/main
change components/foo/version 2
want "self-upstream-date: an ingredient bump publishes the auto version" \
  "version=$(sh "$SCR/release-version.sh" --product d --mode auto 2>/dev/null) publish=yes mode=auto reason=PUBLISH" push refs/heads/main
git reset -q --hard HEAD~1
export GIT_AUTHOR_DATE='2026-12-03T12:00:00Z' GIT_COMMITTER_DATE='2026-12-03T12:00:00Z'
change build/b.sh 'echo 2'
want "self-upstream-date: an own-code change publishes the auto version, dated by it" \
  "version=20261203.1 publish=yes mode=auto reason=PUBLISH=own-code/build/b.sh" push refs/heads/main
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
cd "$R"

# spec: scripts/release-decision.sh --as-main -- a pull request learns what main's push would decide for its merge
#       commit, under keys no release job reads, and --as-main refuses any input that could publish
A="$w/am"; mkdir -p "$A/components/foo" "$A/build" && cd "$A"
git init -q -b main .; git config user.email t@example.com; git config user.name tester
printf '1.2\n' > UPSTREAM_VERSION; printf '1\n' > components/foo/version; printf 'echo\n' > build/b.sh
printf '# x\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n- foo: components/foo/version\n' > INGREDIENTS.md
git add -A; git commit -qm base; git tag 1.2-mavericks.1
RELEASES="1.2-mavericks.1${TAB}$(sh "$SCR/release-state.sh")"
asmain() {  # $1 = event or "" for a developer's shell, $2 = ref; prints the decision on one line
  ( unset GITHUB_EVENT_NAME GITHUB_REF LOCAL_RELEASE; [ -z "$1" ] || export GITHUB_EVENT_NAME="$1"; [ -z "$2" ] || export GITHUB_REF="$2"
    MAVERICKS_RELEASES="$RELEASES" sh "$S" --product x --as-main ) 2>"$w/err" | tr '\n' ' ' | sed 's/ $//'
}
wantam() {  # $1 = what it proves, $2 = expected, $3 = event, $4 = ref
  _got="$(asmain "$3" "$4")" || { echo "FAIL: $1: exited non-zero: $(cat "$w/err")"; exit 1; }
  [ "$_got" = "$2" ] || { echo "FAIL: $1"; echo "    want: $2"; echo "    got:  $_got"; cat "$w/err"; exit 1; }
  echo "PASS $1"
}
wantam "as-main: a pull request changing nothing that ships would not publish" \
  "as_main_version=1.2-mavericks.1 as_main_publish=no as_main_mode=auto as_main_reason=SKIP=already-released/1.2-mavericks.1" pull_request refs/pull/7/merge
change components/foo/version 2
wantam "as-main: a pull request moving an ingredient would publish N+1, as main's push does" \
  "as_main_version=1.2-mavericks.2 as_main_publish=yes as_main_mode=local as_main_reason=PUBLISH" pull_request refs/pull/7/merge
wantam "as-main: a developer's shell decides the same" \
  "as_main_version=1.2-mavericks.2 as_main_publish=yes as_main_mode=local as_main_reason=PUBLISH" "" ""
printf '1.3\n' > UPSTREAM_VERSION; git commit -qam "upstream 1.3"
wantam "as-main: a new upstream would publish its -mavericks.1" \
  "as_main_version=1.3-mavericks.1 as_main_publish=yes as_main_mode=auto as_main_reason=new-version" pull_request refs/pull/7/merge
printf '\n## Conformance deviations\n\n- hold: 1.3 crashes at start; until the fix lands\n' >> INGREDIENTS.md; git commit -qam hold
wantam "as-main: a held product's merge would publish nothing" \
  "as_main_version=1.3-mavericks.1 as_main_publish=no as_main_mode=auto as_main_reason=SKIP=held" pull_request refs/pull/7/merge
asmain pull_request refs/pull/7/merge | tr ' ' '\n' | grep -v '^as_main_' && { echo "FAIL: as-main printed a key a release job reads"; exit 1; }
echo "PASS as-main: every key is as_main_"
refusedam() {  # $1 = what it proves, then env assignments
  _why="$1"; shift
  _rc=0; env "$@" MAVERICKS_RELEASES="$RELEASES" sh "$S" --product x --as-main > "$w/out" 2> "$w/err" || _rc=$?
  [ "$_rc" -eq 2 ] || { echo "FAIL: $_why: exit $_rc, want 2: $(cat "$w/out" "$w/err")"; exit 1; }
  [ ! -s "$w/out" ] || { echo "FAIL: $_why: printed a decision: $(cat "$w/out")"; exit 1; }
  grep -q -- "--as-main" "$w/err" || { echo "FAIL: $_why: stderr does not name --as-main: $(cat "$w/err")"; exit 1; }
  echo "PASS $_why"
}
refusedam "as-main refuses a push run" GITHUB_EVENT_NAME=push GITHUB_REF=refs/heads/main
refusedam "as-main refuses a push to another branch" GITHUB_EVENT_NAME=push GITHUB_REF=refs/heads/try
refusedam "as-main refuses a dispatch" GITHUB_EVENT_NAME=workflow_dispatch GITHUB_REF=refs/heads/main
refusedam "as-main refuses LOCAL_RELEASE" GITHUB_EVENT_NAME=pull_request GITHUB_REF=refs/pull/7/merge LOCAL_RELEASE=true
refusedam "as-main refuses LOCAL_RELEASE=false too: a release input has no place in a pull request" GITHUB_EVENT_NAME=pull_request LOCAL_RELEASE=false
refusedam "as-main refuses a pull_request claiming main's ref" GITHUB_EVENT_NAME=pull_request GITHUB_REF=refs/heads/main
# spec: scripts/release-decision.sh "deliberate-publish" -- a product that declares deliberate-publish ships only when a
#       person dispatches local_release, so no push, and so no merge, publishes it, even a new upstream or a moved ingredient
D="$w/dp"; mkdir -p "$D/components/foo" "$D/build" && cd "$D"
git init -q -b main .; git config user.email t@example.com; git config user.name tester
printf '1.2\n' > UPSTREAM_VERSION; printf '1\n' > components/foo/version; printf 'echo\n' > build/b.sh
printf '# x\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n- foo: components/foo/version\n\n## Conformance deviations\n\n- deliberate-publish: a person decides when this ships\n' > INGREDIENTS.md
git add -A; git commit -qm base; git tag 1.2-mavericks.1
RELEASES="1.2-mavericks.1${TAB}$(sh "$SCR/release-state.sh")"
change components/foo/version 2
( unset LOCAL_RELEASE GITHUB_TRIGGERING_ACTOR GITHUB_ACTOR
  want "deliberate-publish: a push moving an ingredient publishes nothing" \
    "version=1.2-mavericks.1 publish=no mode=auto reason=SKIP=deliberate-publish" push refs/heads/main
  printf '1.3\n' > UPSTREAM_VERSION; git commit -qam "upstream 1.3"
  want "deliberate-publish: a push of a new upstream publishes nothing" \
    "version=1.3-mavericks.1 publish=no mode=auto reason=SKIP=deliberate-publish" push refs/heads/main
  wantam "deliberate-publish: as-main says a merge would publish nothing" \
    "as_main_version=1.3-mavericks.1 as_main_publish=no as_main_mode=auto as_main_reason=SKIP=deliberate-publish" pull_request refs/pull/7/merge
  GITHUB_ACTOR=a-maintainer LOCAL_RELEASE=true; export GITHUB_ACTOR LOCAL_RELEASE
  want "deliberate-publish: a person's local_release dispatch still publishes" \
    "version=1.3-mavericks.1 publish=yes mode=local reason=local-release" workflow_dispatch refs/heads/main ) || exit 1
cd "$R"

if sh "$S" > /dev/null 2>&1; then echo "FAIL: a missing --product must be a usage error"; exit 1; fi
echo "PASS usage"
