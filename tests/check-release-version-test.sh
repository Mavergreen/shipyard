#!/bin/sh
# platform: host-agnostic
# spec: SKILL.md "Versioning" and "Release notes" -- a release's version is the one its declared
#       scheme derives, and a publishing run has committed notes for it unless only pins moved.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
C="$here/../scripts/check-release-version.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/check-release-version-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
n=0
GIT_CEILING_DIRECTORIES="$w"; export GIT_CEILING_DIRECTORIES
TZ=PST8PDT; export TZ
unset GITHUB_REF GITHUB_EVENT_NAME

empty() {   # $1 = name; R becomes a new repo with no commits
  R="$w/$1"
  git init -q "$R"
  git -C "$R" config user.email t@example.com
  git -C "$R" config user.name tester
  git -C "$R" config commit.gpgsign false
}

at() {   # $1 = committer date, $2... = paths to change in $R, committed together
  _d="$1"; shift
  for _p in "$@"; do
    mkdir -p "$(dirname "$R/$_p")"
    n=$((n + 1))
    case "$_p" in
      release-notes/*/changes/*|release-notes/*/rebuild|release-notes/notice) echo "Fixes problem number $n." > "$R/$_p" ;;
      *) echo "$n" >> "$R/$_p" ;;
    esac
  done
  git -C "$R" add -A
  GIT_AUTHOR_DATE="$_d" GIT_COMMITTER_DATE="$_d" git -C "$R" commit -qm "change $*"
}

decl() {   # $1 = a "## Versioning" entry line, committed in $R
  printf '# Ingredients\n\n## Versioning\n\n%s\n' "$1" > "$R/INGREDIENTS.md"
  git -C "$R" add INGREDIENTS.md
  git -C "$R" commit -qm "declare $1"
}

upstream() {   # $1 = upstream file, $2 = its line, committed in $R
  mkdir -p "$(dirname "$R/$1")"
  printf '%s\n' "$2" > "$R/$1"
  git -C "$R" add "$1"
  git -C "$R" commit -qm "upstream $2"
}

chk() {   # $1 = exit code, $2 = text the output must contain (or ""), $3 = what it proves; further args, run in $R
  _code="$1"; _text="$2"; _why="$3"; shift 3
  _rc=0; (cd "$R" && sh "$C" "$@") >"$w/out" 2>&1 || _rc=$?
  [ "$_rc" = "$_code" ] || { echo "FAIL: $_why: want exit $_code, got $_rc"; sed 's/^/    | /' "$w/out"; exit 1; }
  [ -z "$_text" ] || grep -qF -- "$_text" "$w/out" || { echo "FAIL: $_why: output lacks '$_text'"; sed 's/^/    | /' "$w/out"; exit 1; }
}

counter_repo() {
  empty "$1"
  at 2026-10-12T12:00:00Z src/main.c
  decl "- counter"
  upstream UPSTREAM_VERSION 1.0
  git -C "$R" tag v1.0.920
}

counter_repo match
chk 0 "not publishing" "match" --product x --version v1.0.921 --sha HEAD --publishing no
chk 0 "check-release-version: ok — v1.0.921" "match prints ok" --product x --version v1.0.921 --sha HEAD --publishing no
chk 1 "this release is v1.0.921" "vspelling" --product x --version 1.0.921 --sha HEAD --publishing no
chk 1 "check-release-version: " "a refusal starts with the script's name" --product x --version 1.0.921 --sha HEAD --publishing no
chk 2 "" "headnotsha" --product x --version v1.0.921 --sha HEAD~1 --publishing no
grep -qF "check out the commit being released" "$w/out" || { echo "FAIL: headnotsha message"; cat "$w/out"; exit 1; }
chk 2 "yes" "publishingword" --product x --version v1.0.921 --sha HEAD --publishing true
grep -qw "no" "$w/out" || { echo "FAIL: publishingword must name no"; cat "$w/out"; exit 1; }
chk 2 "auto" "modeword" --product x --version v1.0.921 --sha HEAD --publishing no --mode later
chk 2 "" "no --version" --product x --sha HEAD --publishing no

selfdate_repo() {
  empty "$1"
  at 2026-10-25T12:00:00Z payload/x menubar/y
  decl "- self-upstream-date"
  git -C "$R" tag 20261025.19
}

selfdate_repo mismatch
at 2026-11-24T12:00:00Z payload/x
at 2026-11-24T13:00:00Z menubar/y
chk 1 "version 20261025.20 but own code changed on 2026-11-24 (menubar/, payload/): this release is 20261124.1 under --mode auto — release.yml must take its version from release-version.sh" \
  "mismatch" --product x --version 20261025.20 --sha HEAD --publishing no

selfdate_repo manydirs
at 2026-11-24T12:00:00Z a/1 b/1 c/1 d/1 e/1 f/1 top.c
chk 1 "own code changed on 2026-11-24 (a/, b/, c/, d/, e/, …): this release" "dirs cut to five" \
  --product x --version 20261025.20 --sha HEAD --publishing no

R="$w/mismatch"
chk 1 "no release notes for 20261124.1 — add release-notes/next/changes/<slug> (own code changed since 20261025.19: menubar/, payload/)" \
  "notes" --product x --version 20261124.1 --sha HEAD --publishing yes
at 2026-11-24T14:00:00Z release-notes/next/changes/stop-stays
chk 0 "check-release-version: ok — 20261124.1" "committed notes pass" --product x --version 20261124.1 --sha HEAD --publishing yes

# spec: SKILL.md "Release notes" -- a pull request is told, as a warning, what main's release would refuse
selfdate_repo prnotes
at 2026-11-24T12:00:00Z payload/x
GITHUB_EVENT_NAME=pull_request; export GITHUB_EVENT_NAME
chk 0 "::warning title=release notes::check-release-version: no release notes for 20261124.1 — add release-notes/next/changes/<slug> (own code changed since 20261025.19: payload/) (main's release after this merges refuses it)" \
  "a pull request without notes is warned" --product x --version 20261124.1 --sha HEAD --publishing no
at 2026-11-24T13:00:00Z release-notes/next/changes/payload-fix
chk 0 "check-release-version: ok — 20261124.1 (committed notes in release-notes/next/changes/)" \
  "a pull request with notes passes" --product x --version 20261124.1 --sha HEAD --publishing no
grep -qF "::warning title=release notes" "$w/out" && { echo "FAIL: a pull request with notes was warned"; cat "$w/out"; exit 1; }
printf 'see `foo`\n' > "$R/release-notes/next/changes/payload-fix"; git -C "$R" commit -qam "backticks"
chk 1 "check-release-version: release-notes/next/changes/payload-fix:" \
  "prsentence: a pull request with a bad sentence fails" --product x --version 20261124.1 --sha HEAD --publishing no
grep -qF "::warning title=release notes" "$w/out" && { echo "FAIL: a bad sentence fails a pull request, not a warning"; cat "$w/out"; exit 1; }
printf '%s\n' "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty twenty-one twenty-two twenty-three twenty-four twenty-five twenty-six twenty-seven twenty-eight twenty-nine thirty thirty-one." \
  > "$R/release-notes/next/changes/payload-fix"; git -C "$R" commit -qam "31 words"
chk 1 "release-notes/next/changes/payload-fix:" "prsentence: a pull request with a 31-word note fails" \
  --product x --version 20261124.1 --sha HEAD --publishing no
unset GITHUB_EVENT_NAME
chk 0 "not publishing, so notes are not required" "a push that does not publish is not asked for notes" \
  --product x --version 20261124.1 --sha HEAD --publishing no

# spec: scripts/check-release-version.sh --if-merged-publishes -- a pull request whose merge publishes is held to
#       the publish's notes checks and fails; one whose merge does not publish is not asked for notes
asmain_repo() {   # $1 = name; a self-upstream-date repo with declared state, its release recorded in RELEASES
  empty "$1"
  mkdir -p "$R/components/foo" "$R/.github/workflows"
  printf '1\n' > "$R/components/foo/version"; printf '2026.1\n' > "$R/UPSTREAM_VERSION"
  printf '# x\n\n## Versioning\n\n- self-upstream-date\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n- foo: components/foo/version\n' > "$R/INGREDIENTS.md"
  at 2026-10-25T12:00:00Z payload/x
  git -C "$R" tag 20261025.1
  RELEASES="20261025.1$(printf '\t')$(cd "$R" && sh "$here/../scripts/release-state.sh")"
  MAVERICKS_RELEASES="$RELEASES"; export MAVERICKS_RELEASES
}
asmain_repo ifmerged
at 2026-11-24T12:00:00Z payload/x
chk 2 "--if-merged-publishes" "if-merged: only a run that does not publish asks" \
  --product x --version 20261124.1 --sha HEAD --publishing yes --if-merged-publishes yes
chk 2 "--if-merged-publishes" "if-merged: yes or no" --product x --version 20261124.1 --sha HEAD --publishing no --if-merged-publishes maybe
chk 2 "" "if-merged: not with --shipping" --product x --sha HEAD --shipping --if-merged-publishes yes
GITHUB_EVENT_NAME=pull_request; export GITHUB_EVENT_NAME
chk 1 "check-release-version: no release notes for 20261124.1 — add release-notes/next/changes/<slug> (own code changed since 20261025.1: payload/) — merging this publishes 20261124.1" \
  "if-merged yes: a pull request whose merge publishes fails without notes" \
  --product x --version 20261124.1 --sha HEAD --publishing no --if-merged-publishes yes
grep -qF "::" "$w/out" && { echo "FAIL: if-merged yes is a failure, not an annotation"; cat "$w/out"; exit 1; }
chk 0 "check-release-version: ok — 20261124.1 (merging this does not publish, so notes are not required)" \
  "if-merged no: a pull request whose merge does not publish passes without notes" \
  --product x --version 20261124.1 --sha HEAD --publishing no --if-merged-publishes no
grep -qF "::" "$w/out" && { echo "FAIL: if-merged no annotated"; cat "$w/out"; exit 1; }
unset GITHUB_EVENT_NAME
chk 1 "merging this publishes 20261124.1" "if-merged yes: a developer's shell asks the same" \
  --product x --version 20261124.1 --sha HEAD --publishing no --if-merged-publishes yes
mkdir -p "$R/release-notes/next/changes"; printf 'see `foo`\n' > "$R/release-notes/next/changes/payload-fix"
git -C "$R" add -A; git -C "$R" commit -qm "bad note"
chk 1 "release-notes/next/changes/payload-fix:" "if-merged no: a bad sentence still fails" \
  --product x --version 20261124.1 --sha HEAD --publishing no --if-merged-publishes no
echo "Fixes the payload." > "$R/release-notes/next/changes/payload-fix"; git -C "$R" commit -qam "good note"
chk 0 "check-release-version: ok — 20261124.1 (committed notes in release-notes/next/changes/)" \
  "if-merged yes: committed notes pass" --product x --version 20261124.1 --sha HEAD --publishing no --if-merged-publishes yes

# spec: scripts/check-release-version.sh "as-main shadow" -- with no --if-merged-publishes, a pull request also says
#       what the check would have answered had its merge's publish decision been asked, and never fails for it
asmain_repo shadow
printf 'run: sh "$SHIPYARD_SCRIPTS/release-decision.sh" --product x\n' > "$R/.github/workflows/release.yml"
git -C "$R" add -A; git -C "$R" commit -qm workflow
at 2026-11-24T12:00:00Z payload/x
GITHUB_EVENT_NAME=pull_request; export GITHUB_EVENT_NAME
chk 0 "::warning title=as-main shadow::as-main-shadow verdict=would-fail version=20261124.1 reason=no release notes for 20261124.1" \
  "shadow: a merge that publishes without notes would fail" --product x --version 20261124.1 --sha HEAD --publishing no
grep -qF "::warning title=release notes::" "$w/out" || { echo "FAIL: the shadow replaced the advisory warning"; cat "$w/out"; exit 1; }
at 2026-11-24T13:00:00Z release-notes/next/changes/payload-fix
chk 0 "::notice title=as-main shadow::as-main-shadow verdict=would-pass version=20261124.1 reason=committed notes" \
  "shadow: a merge that publishes with notes would pass" --product x --version 20261124.1 --sha HEAD --publishing no
asmain_repo shadowskip
printf 'run: sh "$SHIPYARD_SCRIPTS/release-decision.sh" --product x\n' > "$R/.github/workflows/release.yml"
git -C "$R" add -A; git -C "$R" commit -qm workflow
v="$(cd "$R" && sh "$here/../scripts/release-version.sh" --product x --mode auto 2>/dev/null)"
chk 0 "::notice title=as-main shadow::as-main-shadow verdict=would-pass version=$v reason=merging this does not publish (SKIP=already-released/20261025.1)" \
  "shadow: a merge that does not publish would pass" --product x --version "$v" --sha HEAD --publishing no
asmain_repo shadowunknown
at 2026-11-24T12:00:00Z payload/x
chk 0 "::warning title=as-main shadow::as-main-shadow verdict=unknown reason=no as-main decision for this repo" \
  "shadow: a repo whose workflows never ask release-decision.sh is unknown, not green or red" \
  --product x --version 20261124.1 --sha HEAD --publishing no
# spec: scripts/check-release-version.sh "deliberate-publish" -- a declared deliberate-publish is decided, not unknown:
#       its merge never publishes, whether or not a workflow asks release-decision.sh
asmain_repo shadowdp
printf '\n## Conformance deviations\n\n- deliberate-publish: a person decides when this ships\n' >> "$R/INGREDIENTS.md"
git -C "$R" add -A; git -C "$R" commit -qm deliberate
at 2026-11-24T12:00:00Z payload/x
chk 0 "::notice title=as-main shadow::as-main-shadow verdict=would-pass reason=deliberate-publish: a merge never publishes" \
  "shadow: a deliberate-publish repo with no release-decision.sh would pass" --product x --version 20261124.1 --sha HEAD --publishing no
printf 'run: sh "$SHIPYARD_SCRIPTS/release-decision.sh" --product x\n' > "$R/.github/workflows/release.yml"
git -C "$R" add -A; git -C "$R" commit -qm workflow
chk 0 "::notice title=as-main shadow::as-main-shadow verdict=would-pass reason=deliberate-publish: a merge never publishes" \
  "shadow: so does one whose workflow asks release-decision.sh" --product x --version 20261124.1 --sha HEAD --publishing no
R="$w/shadow"; LOCAL_RELEASE=true; export LOCAL_RELEASE
chk 0 "as-main-shadow verdict=unknown reason=release-decision: --as-main with LOCAL_RELEASE=true" \
  "shadow: a decision that cannot be asked is unknown, and the job still passes" --product x --version 20261124.1 --sha HEAD --publishing no
unset LOCAL_RELEASE
# spec: scripts/check-release-version.sh "as-main shadow" -- an unknown says the failing script's own headline and
#       its first detail line, not whatever explanation line stderr happened to end on (ca-certs 51189190875)
saved_releases="$MAVERICKS_RELEASES"; unset MAVERICKS_RELEASES
printf '#!/bin/sh\necho "To use GitHub CLI in a GitHub Actions workflow, set the GH_TOKEN environment variable." >&2\nexit 4\n' > "$w/nogh"
chmod +x "$w/nogh"
saved_repo="${GITHUB_REPOSITORY-}"; GITHUB_REPOSITORY=Mavergreen/x; export GITHUB_REPOSITORY  # CI sets its own
MAVERICKS_GH="$w/nogh"; export MAVERICKS_GH
chk 0 "as-main-shadow verdict=unknown reason=release-needed: gh could not read repos/Mavergreen/x/releases -- refusing to decide (To use GitHub CLI in a GitHub Actions workflow, set the GH_TOKEN environment variable.)" \
  "shadow: a step with no token is unknown, and says why" --product x --version 20261124.1 --sha HEAD --publishing no
unset MAVERICKS_GH
# spec: scripts/release-needed.sh "no GH_TOKEN" -- on GitHub Actions, a check step with no token is unknown for a
#       reason that names the variable the step lacks, never gh's generic advice; the job still passes
saved_ga="${GITHUB_ACTIONS-}"; saved_ght="${GH_TOKEN-}"; saved_gt="${GITHUB_TOKEN-}"
GITHUB_ACTIONS=true; export GITHUB_ACTIONS; unset GH_TOKEN GITHUB_TOKEN
chk 0 "as-main-shadow verdict=unknown reason=release-needed: no GH_TOKEN on this step, so gh cannot read repos/Mavergreen/x/releases -- refusing to decide (set GH_TOKEN: " \
  "shadow: on Actions, a step with no GH_TOKEN says so" --product x --version 20261124.1 --sha HEAD --publishing no
if [ -n "$saved_ga" ]; then GITHUB_ACTIONS="$saved_ga"; else unset GITHUB_ACTIONS; fi
if [ -n "$saved_ght" ]; then GH_TOKEN="$saved_ght"; export GH_TOKEN; fi
if [ -n "$saved_gt" ]; then GITHUB_TOKEN="$saved_gt"; export GITHUB_TOKEN; fi
MAVERICKS_RELEASES="$saved_releases"; export MAVERICKS_RELEASES
if [ -n "$saved_repo" ]; then GITHUB_REPOSITORY="$saved_repo"; else unset GITHUB_REPOSITORY; fi
unset LOCAL_RELEASE GITHUB_EVENT_NAME
chk 0 "not publishing" "shadow: only a pull request" --product x --version 20261124.1 --sha HEAD --publishing no
grep -qF "as-main-shadow" "$w/out" && { echo "FAIL: a push printed the shadow"; cat "$w/out"; exit 1; }
unset MAVERICKS_RELEASES

# spec: SKILL.md "Release notes" -- a note whose name the release would skip is named, on every run
selfdate_repo badslug
at 2026-11-24T12:00:00Z payload/x release-notes/next/changes/linux-libLTO
chk 1 "release-notes/next/changes/linux-libLTO: a note's name must match [a-z0-9-]+, or the release skips it — git mv it to a lowercase name" \
  "an uppercase note name is refused by name" --product x --version 20261124.1 --sha HEAD --publishing no
chk 1 "linux-libLTO: a note's name must match" "and refused when publishing" --product x --version 20261124.1 --sha HEAD --publishing yes

# spec: SKILL.md "Release notes" -- a publishing run refuses at version-check the sentences
#       release-notes.sh would refuse at the build's notes step.
sentence_case() {   # $1 = case, $2 = notes path under release-notes/, $3 = its text, $4 = the complaint
  selfdate_repo "$1"
  at 2026-11-24T12:00:00Z payload/x release-notes/next/changes/fine
  mkdir -p "$(dirname "$R/release-notes/$2")"
  printf '%s\n' "$3" > "$R/release-notes/$2"
  git -C "$R" add -A; git -C "$R" commit -qm "notes $2"
  chk 1 "release-notes/$2: $4 — release-notes.sh would refuse it" "$1" --product x --version 20261124.1 --sha HEAD --publishing yes
  chk 0 "not publishing" "$1, not publishing" --product x --version 20261124.1 --sha HEAD --publishing no
}
sentence_case longnote next/changes/long "$(printf 'word %.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31)end." "32 words; at most 30 words"
sentence_case termnote next/changes/term "The CI now passes." "internal term 'CI' is not allowed"
sentence_case anglenote next/changes/angle "Accepts <tags> now." "contains formatting character '<'"
sentence_case rebuildnote next/rebuild "rebuild everything" "must end with '.', '!' or '?'"
sentence_case noticenote notice "Uses the shipyard updater." "internal term 'shipyard' is not allowed"

selfdate_repo shipyardword
at 2026-11-24T12:00:00Z payload/x
mkdir -p "$R/release-notes/next/changes"
echo "The shipyard updater relaunches cleanly." > "$R/release-notes/next/changes/word"
git -C "$R" add -A; git -C "$R" commit -qm notes
chk 0 "check-release-version: ok — 20261124.1" "shipyard may name itself, as release-notes.sh allows" \
  --product shipyard --version 20261124.1 --sha HEAD --publishing yes
chk 1 "internal term 'shipyard' is not allowed" "another product may not" --product x --version 20261124.1 --sha HEAD --publishing yes

port_repo() {   # $1 = case, $2 = the "## Versioning" entry, $3 = upstream file
  empty "$1"
  at 2026-10-12T12:00:00Z src/main.c payload/a components/zlib/version
  decl "$2"
  upstream "$3" 1.2
  git -C "$R" tag 1.2-mavericks.1
}

port_repo offmain "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z src/main.c release-notes/next/changes/fix
(GITHUB_REF=refs/heads/try-a-thing; export GITHUB_REF; chk 1 "refs/heads/try-a-thing is not refs/heads/main" "a publishing run off main" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes) || exit 1
(GITHUB_REF=refs/heads/try-a-thing; export GITHUB_REF; chk 0 "not publishing" "a non-publishing run off main" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing no) || exit 1
(GITHUB_REF=refs/heads/main; export GITHUB_REF; chk 0 "check-release-version: ok — 1.2-mavericks.2" "a publishing run on main" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes) || exit 1

port_repo minted "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z src/main.c release-notes/next/changes/fix
chk 1 "1.2-mavericks.1 is already tagged on another commit" "minted, auto names a released tag" \
  --product x --version 1.2-mavericks.1 --sha HEAD --publishing yes
chk 0 "not publishing" "minted, a non-publishing run may name it" --product x --version 1.2-mavericks.1 --sha HEAD --publishing no
git -C "$R" tag -f 1.2-mavericks.1 >/dev/null
chk 0 "check-release-version: ok — 1.2-mavericks.1" "minted here, a retried publish passes" \
  --product x --version 1.2-mavericks.1 --sha HEAD --publishing yes

port_repo pinsonly "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z components/zlib/version
chk 0 "check-release-version: ok — 1.2-mavericks.2" "pinsonly" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes
printf '## What changed\n\nthings\n' > "$w/bare-notes"
chk 1 "do not say what moved" "pinsonly, generated notes without markers" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/bare-notes"
printf '## What changed\n\n### Build ingredients\n\n- zlib\n' > "$w/ingr-notes"
chk 0 "" "pinsonly, generated notes with Build ingredients" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/ingr-notes"
printf -- '- New upstream: 1.3\n' > "$w/up-notes"
chk 0 "" "pinsonly, generated notes with New upstream" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/up-notes"

port_repo upstreamfile "- rt: port rt/UPSTREAM_VERSION" rt/UPSTREAM_VERSION
upstream rt/UPSTREAM_VERSION 1.3
chk 0 "check-release-version: ok — 1.3-mavericks.1" "the declared upstream file is a pin, not own code" \
  --product rt --version 1.3-mavericks.1 --sha HEAD --publishing yes

bump() {   # $1 = commit message; commits $R's working tree
  git -C "$R" add -A
  git -C "$R" commit -qm "$1"
}

pin_repo() {   # $1 = case, $2 = a "## Conformance deviations" entry or ""; a counter repo with pins outside the default list
  empty "$1"
  mkdir -p "$R/.github/workflows" "$R/scripts"
  printf '%s\n' 'on:' '  push:' '    paths:' '      - tools.env' '      - pins.env' 'jobs:' '  r:' \
    '    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1' '    with:' \
    '      own-upstream-paths: "pins.env:SWIFT_VERSION"' > "$R/.github/workflows/repackage-on-ingredient-bump.yml"
  printf 'RECAULK_VERSION=1\n' > "$R/scripts/recaulk.pin"
  printf 'T=1\n' > "$R/tools.env"
  printf '# the pins\nSWIFT_VERSION=5.9\nLLVM_REF=abc\n' > "$R/pins.env"
  printf '# Ingredients\n\n## Versioning\n\n- counter\n\n## Conformance deviations\n\n%s\n' "$2" > "$R/INGREDIENTS.md"
  at 2026-10-12T12:00:00Z src/main.c
  upstream UPSTREAM_VERSION 1.0
  git -C "$R" tag v1.0.920
}

pin_repo pinundeclared ""
at 2026-10-13T12:00:00Z scripts/recaulk.pin
chk 1 "own code changed since v1.0.920: scripts/" "an undeclared .pin is own code" --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo pindeclared "- pin:scripts/*.pin: Renovate bumps them"
at 2026-10-13T12:00:00Z scripts/recaulk.pin
chk 0 "check-release-version: ok — v1.0.921 (only pins moved since v1.0.920)" "a declared pin: glob is a pin" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo callerpin ""
at 2026-10-13T12:00:00Z tools.env
chk 0 "only pins moved since v1.0.920" "a path the repackage caller watches is a pin" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo digestpin ""
at 2026-10-13T12:00:00Z components/clang22/version components/clang22/linux-sha256 components/clang22/sha256
chk 0 "only pins moved since v1.0.920" "a digest beside a component's version is part of that pin" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo componentpatch ""
at 2026-10-13T12:00:00Z components/linux-apfs/patches/0001-x.patch
chk 1 "own code changed since v1.0.920: components/" "a component's patch is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo testdata ""
at 2026-10-13T12:00:00Z internal/drift/testdata/r/.github/workflows/release.yml components/golang/version
chk 0 "only pins moved since v1.0.920" "a testdata fixture is not own code" --product x --version v1.0.921 --sha HEAD --publishing yes

gomod_repo() {   # $1 = case; a pin_repo whose tagged tree is a Go module
  pin_repo "$1" ""
  printf 'module example.com/x\n\ngo 1.27\n\nrequire (\n\tgolang.org/x/crypto v0.60.0\n)\n\nrequire golang.org/x/sys v0.50.0 // indirect\n' > "$R/go.mod"
  printf 'golang.org/x/crypto v0.60.0 h1:a\n' > "$R/go.sum"
  bump "go module"
  git -C "$R" tag -f v1.0.920 >/dev/null
}

gomod_repo gomodbump
sed 's/crypto v0.60.0/crypto v0.61.0/; s/sys v0.50.0/sys v0.51.0/' "$R/go.mod" > "$R/go.mod.new" && mv "$R/go.mod.new" "$R/go.mod"
printf 'golang.org/x/crypto v0.61.0 h1:b\n' > "$R/go.sum"
bump "bump crypto"
chk 0 "only pins moved since v1.0.920" "a go.mod whose require versions alone moved is a pin, and go.sum with it" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

gomod_repo gomodcode
printf '\nreplace golang.org/x/crypto => ../crypto\n' >> "$R/go.mod"
bump "replace crypto"
chk 1 "own code changed since v1.0.920: go.mod" "a go.mod directive beyond a require version is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

gomod_repo gomodlang
sed 's/^go 1.27$/go 1.28/' "$R/go.mod" > "$R/go.mod.new" && mv "$R/go.mod.new" "$R/go.mod"
bump "go 1.28"
chk 1 "own code changed since v1.0.920: go.mod" "the go directive is the module's language version, own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

echo_repo() {   # $1 = case; a pin_repo with an openssh pin, a golden listing that echoes it and a test with a derived digest
  pin_repo "$1" ""
  mkdir -p "$R/components/openssh" "$R/internal/golden"
  printf '10.6p2-mavericks.16\n' > "$R/components/openssh/version"
  printf 'component:openssh\t10.6p2-mavericks.16\npayload\tabsent\n' > "$R/internal/golden/listing.txt"
  printf 'package pins\n\nconst want = "%s"\n' "$(printf a%.0s $(seq 64))" > "$R/internal/pins_test.go"
  bump "openssh .16"
  git -C "$R" tag -f v1.0.920 >/dev/null
}
echo_bump() {   # moves the openssh pin and regenerates what echoes it
  printf '10.6p2-mavericks.18\n' > "$R/components/openssh/version"
  sed 's/mavericks\.16/mavericks.18/' "$R/internal/golden/listing.txt" > "$R/l.new" && mv "$R/l.new" "$R/internal/golden/listing.txt"
  sed "s/\"a*\"/\"$(printf b%.0s $(seq 64))\"/" "$R/internal/pins_test.go" > "$R/p.new" && mv "$R/p.new" "$R/internal/pins_test.go"
}

echo_repo pinecho
echo_bump
bump "openssh .18"
chk 0 "only pins moved since v1.0.920" "a golden that echoes the moved pin, and a test's derived digest, are not own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

echo_repo pinechomore
echo_bump
printf 'payload\tpresent\n' >> "$R/internal/golden/listing.txt"
bump "openssh .18 and a listing change"
chk 1 "own code changed since v1.0.920: internal/" "a regenerated file that also changes anything else is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

echo_repo pinechoword
echo_bump
sed 's/component:openssh/component:sshd/' "$R/internal/golden/listing.txt" > "$R/l.new" && mv "$R/l.new" "$R/internal/golden/listing.txt"
bump "openssh .18, renamed"
chk 1 "own code changed since v1.0.920: internal/" "another token changed on an echo line is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

echo_repo hexnopin
sed "s/\"a*\"/\"$(printf c%.0s $(seq 64))\"/" "$R/internal/pins_test.go" > "$R/p.new" && mv "$R/p.new" "$R/internal/pins_test.go"
bump "a new digest, no pin moved"
chk 1 "own code changed since v1.0.920: internal/" "a digest swap with no pin moved is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo keyedpin ""
sed 's/LLVM_REF=abc/LLVM_REF=def/' "$R/pins.env" > "$R/pins.env.new" && mv "$R/pins.env.new" "$R/pins.env"
bump "bump llvm"
chk 0 "only pins moved since v1.0.920" "a path:KEY file whose assignments moved is a pin" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo keyedcode ""
sed 's/# the pins/# the pins, read by build.sh/' "$R/pins.env" > "$R/pins.env.new" && mv "$R/pins.env.new" "$R/pins.env"
bump "reword"
chk 1 "own code changed since v1.0.920: pins.env" "a non-pin line of a path:KEY file is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

pin_repo keyedderived ""
sed 's/LLVM_REF=abc/LLVM_REF="$(cat llvm.ref)"/' "$R/pins.env" > "$R/pins.env.new" && mv "$R/pins.env.new" "$R/pins.env"
bump "derive llvm"
chk 1 "own code changed since v1.0.920: pins.env" "a derived assignment in a path:KEY file is own code" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

wf() {   # $1 = checkout line's ref and comment, $2 = run line, $3 = scan's ref, $4 = an extra line; written to $R
  mkdir -p "$R/.github/workflows"
  printf 'on: push\njobs:\n  build:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/checkout@%s\n      - run: %s\n%s  scan:\n    uses: Mavergreen/shipyard/.github/workflows/scan.yml@%s\n' \
    "$1" "$2" "$4" "$3" > "$R/.github/workflows/ci.yml"
}

action_repo() {   # $1 = case; a port repo whose tagged workflow pins two actions
  empty "$1"
  wf "0123abc # v4.1.1" make v1 ""
  at 2026-10-12T12:00:00Z src/main.c components/zlib/version
  decl "- port"
  upstream UPSTREAM_VERSION 1.2
  git -C "$R" tag 1.2-mavericks.1
}

action_repo actionbump
wf "4567def # v4.2.0" make v2 ""
bump "bump actions"
chk 0 "check-release-version: ok — 1.2-mavericks.2 (only pins moved" "actionbump" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes
printf '## What changed\n\n### Pinned actions\n\n- actions/checkout: v4.1.1 → v4.2.0\n' > "$w/act-notes"
chk 0 "" "actionbump, generated notes with Pinned actions" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/act-notes"
chk 1 "do not say what moved" "actionbump, generated notes without markers" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/bare-notes"

action_repo actionlogic
wf "4567def # v4.2.0" "make check" v1 ""
bump "bump checkout, and test too"
# spec: scripts/check-release-version.sh step 8 -- "needs a note" is "needs a release": a product's .github/ is CI,
#       which own-code-pathspecs.sh (and so release-needed.sh --own-code) leaves out, so it asks for no note
chk 0 "only pins moved" "actionlogic: a CI change beside an action bump needs no note" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes
# spec: scripts/check-release-version.sh step 8 -- shipyard's .github/ is its product (reusable workflows and
#       actions run @v1), so there a change beyond an action's ref still needs a note
chk 1 "no release notes for 1.2-mavericks.2 — add release-notes/next/changes/<slug> (.github/ changed other than an action's ref since 1.2-mavericks.1: .github/workflows/ci.yml)" \
  "actionlogic, shipyard" --product shipyard --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

action_repo actionadd
wf "0123abc # v4.1.1" make v1 "      - uses: actions/cache@v4
"
bump "cache"
chk 1 "no release notes for 1.2-mavericks.2" "actionadd" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

action_repo actionmixed
wf "4567def # v4.2.0" make v1 ""
at 2026-10-13T12:00:00Z components/zlib/version
chk 0 "only pins moved" "mixed" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

port_repo workflowonly "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z .github/workflows/ci.yml
chk 1 "no pin moved since 1.2-mavericks.1" "workflowonly: a CI-only change is no release, so a release of it is refused" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes
chk 1 ".github/ changed other than an action's ref" "workflowonly, shipyard" --product shipyard --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

port_repo modes "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z src/main.c
chk 1 "this release is 1.2-mavericks.1 under --mode auto, and 1.2-mavericks.2 under --mode local — pass check-release-version.sh the --mode local that release-version.sh used" \
  "a local release checked without --mode names --mode local" --product x --version 1.2-mavericks.2 --sha HEAD --publishing no
chk 1 "and 1.2-mavericks.1 under --mode auto — pass check-release-version.sh the --mode auto" \
  "an auto release checked under --mode local names --mode auto" --product x --version 1.2-mavericks.1 --sha HEAD --mode local --publishing no
chk 1 "this release is 1.2-mavericks.1 under --mode auto — release.yml must take its version from release-version.sh" \
  "a version neither mode derives names no mode" --product x --version 1.2-mavericks.7 --sha HEAD --publishing no
chk 0 "ok — 1.2-mavericks.2" "the local release under --mode local" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing no

port_repo rename "- port" UPSTREAM_VERSION
mkdir -p "$R/ingredients"; git -C "$R" mv payload/a ingredients/a
git -C "$R" commit -qm "move a"
chk 1 "own code changed" "rename" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

port_repo nested "- w: port" UPSTREAM_VERSION
at 2026-10-12T13:00:00Z release-notes/w/1.2-mavericks.1/changes/first
at 2026-10-13T12:00:00Z src/main.c release-notes/next/changes/x
chk 1 "release-notes/w/next/changes/<slug>" "nested" --product w --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

# spec: SKILL.md "Release notes" -- a notes directory for a version not yet tagged is refused, saying
#       where its entries go; a shipped entry, edited, is refused; the next release ships only its own.
port_repo unreleased "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z src/main.c release-notes/1.2-mavericks.2/changes/fix
chk 1 "release-notes/1.2-mavericks.2 names 1.2-mavericks.2, which is not released — move its entries into release-notes/next/" \
  "unreleased" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes
chk 1 "git mv release-notes/1.2-mavericks.2/* release-notes/next/" "unreleased, not publishing: refused here on Linux, not later in a macOS build" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing no

port_repo shipped "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z src/main.c release-notes/next/changes/fix
git -C "$R" tag 1.2-mavericks.2
at 2026-10-14T12:00:00Z src/main.c
chk 1 "no release notes for 1.2-mavericks.3" "a shipped entry is not the next release's" --product x --version 1.2-mavericks.3 --sha HEAD --mode local --publishing yes
at 2026-10-14T13:00:00Z release-notes/next/changes/fix
chk 1 "release-notes/next/changes/fix shipped in an earlier release" "an edited shipped entry" --product x --version 1.2-mavericks.3 --sha HEAD --mode local --publishing yes
chk 1 "release-notes/next/changes/fix shipped in an earlier release" "an edited shipped entry, not publishing" --product x --version 1.2-mavericks.3 --sha HEAD --mode local --publishing no

semver_repo() {   # $1 = case
  empty "$1"
  at 2026-10-12T12:00:00Z src/main.c
  decl "- semver"
  git -C "$R" tag v1.2.5
}

semver_repo next
at 2026-10-13T12:00:00Z src/main.c release-notes/next/changes/feature
mkdir -p "$R/release-notes/next"
printf 'minor\n' > "$R/release-notes/next/kind"
git -C "$R" add release-notes
git -C "$R" commit -qm "kind"
chk 0 "ok — v1.3.0 (committed notes in release-notes/next/changes/)" "semver next/ with its kind" --product x --version v1.3.0 --sha HEAD --publishing yes
git -C "$R" tag v1.3.0
at 2026-10-14T12:00:00Z src/main.c release-notes/next/changes/later
chk 1 "semver release v1.3.1 has no kind" "a kind v1.3.0 shipped is not v1.3.1's" --product x --version v1.3.1 --sha HEAD --publishing yes

semver_repo semverkind
at 2026-10-13T12:00:00Z src/main.c release-notes/next/changes/fix
chk 1 "semver release v1.2.6 has no kind — write major, minor or patch to release-notes/next/kind" "semverkind" \
  --product x --version v1.2.6 --sha HEAD --publishing yes
chk 0 "" "semverkind, not publishing" --product x --version v1.2.6 --sha HEAD --publishing no

semver_repo semverpinonly
at 2026-10-13T12:00:00Z components/cctools/version
chk 0 "ok — v1.2.6" "an ingredient-only release has no API change to declare, so it is the patch step without a kind" \
  --product x --version v1.2.6 --sha HEAD --publishing yes
mkdir -p "$R/release-notes/next"; printf 'minor\n' > "$R/release-notes/next/kind"
bump "kind"
chk 0 "ok — v1.3.0" "a declared kind still wins over an ingredient-only release" --product x --version v1.3.0 --sha HEAD --publishing yes

ships() {   # $1 = yes or no, $2 = what it proves; further args, run in $R
  _want="$1"; _why="$2"; shift 2
  _rc=0; (cd "$R" && sh "$C" --shipping --product x --sha HEAD "$@") >"$w/out" 2>&1 || _rc=$?
  [ "$_rc" = 0 ] && [ "$(cat "$w/out")" = "$_want" ] || { echo "FAIL: $_why: want '$_want' and exit 0, got exit $_rc"; sed 's/^/    | /' "$w/out"; exit 1; }
}

counter_repo shipreadme
at 2026-10-13T12:00:00Z README.md
ships no "a README-only push does not ship"
at 2026-10-13T13:00:00Z tests/a-test.sh release-notes/next/changes/x
ships no "tests and release notes do not ship"
at 2026-10-13T14:00:00Z src/main.c
ships yes "own code ships"

counter_repo shipworkflow
at 2026-10-13T12:00:00Z .github/workflows/ci.yml
ships yes "a workflow ships: consumers run it"

counter_repo shippin
at 2026-10-13T12:00:00Z components/zlib/version
ships yes "a pin ships"

counter_repo shipexclude
printf '# Ingredients\n\n## Versioning\n\n- counter\n\n## Conformance deviations\n\n- self-upstream-exclude:docs/**: prose\n' > "$R/INGREDIENTS.md"
at 2026-10-13T12:00:00Z docs/guide.txt
ships no "a self-upstream-exclude glob does not ship"

empty shipbumped
at 2026-10-12T12:00:00Z src/main.c
decl "- port"
upstream UPSTREAM_VERSION 1.1
git -C "$R" tag 1.1-mavericks.1
at 2026-10-13T12:00:00Z src/main.c
upstream UPSTREAM_VERSION 1.2
git -C "$R" tag 1.2-mavericks.1
ships yes "a retry on the commit the derived tag names still ships"
at 2026-10-14T12:00:00Z README.md
ships no "a README-only push after a released upstream bump does not ship: the derived tag is merged, so it is the base"
at 2026-10-14T13:00:00Z src/main.c
ships yes "own code after a released upstream bump ships"

empty shipfirst
at 2026-10-12T12:00:00Z README.md
decl "- counter"
upstream UPSTREAM_VERSION 1.0
ships yes "a first release ships"

R="$w/shipreadme"
_rc=0; (cd "$R" && sh "$C" --shipping --product x --sha HEAD~1) >"$w/out" 2>&1 || _rc=$?
[ "$_rc" = 2 ] || { echo "FAIL: --shipping checks the checkout is SHA, got exit $_rc"; cat "$w/out"; exit 1; }

empty first
at 2026-10-12T12:00:00Z src/main.c
decl "- port"
upstream UPSTREAM_VERSION 1.2
chk 1 "no release notes for 1.2-mavericks.1 — add release-notes/next/changes/<slug> (a first release)" "first" \
  --product x --version 1.2-mavericks.1 --sha HEAD --mode local --publishing yes

echo "check-release-version-test: ok"
