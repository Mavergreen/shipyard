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
chk 1 "no release notes for 20261124.1 — add release-notes/20261124.1/changes/<slug> (own code changed since 20261025.19: menubar/, payload/)" \
  "notes" --product x --version 20261124.1 --sha HEAD --publishing yes
at 2026-11-24T14:00:00Z release-notes/20261124.1/changes/stop-stays
chk 0 "check-release-version: ok — 20261124.1" "committed notes pass" --product x --version 20261124.1 --sha HEAD --publishing yes

# spec: scripts/check-release-version.sh -- a publishing decision checks the committed note files and the materialized files must agree.
note="$R/release-notes/20261124.1/changes/stop-stays"
cp "$note" "$w/commit-note"
printf 'Changes a different feature.\n' > "$note"
chk 1 "notes file differs from the commit" "dirty note cannot stand in for committed evidence" \
  --product x --version 20261124.1 --sha HEAD --publishing yes
rm "$note"
chk 1 "notes file differs from the commit" "missing note cannot pass using only the tree entry" \
  --product x --version 20261124.1 --sha HEAD --publishing yes
ln -s "$w/commit-note" "$note"
chk 1 "notes file differs from the commit" "a symlink cannot replace committed evidence" \
  --product x --version 20261124.1 --sha HEAD --publishing yes
rm "$note"
cp "$w/commit-note" "$note"
: > "$w/empty-body"
chk 1 "must be a nonempty regular artifact" "committed source notes do not excuse an empty staged body" \
  --product x --version 20261124.1 --sha HEAD --publishing yes --notes-file "$w/empty-body"

# spec: SKILL.md "Release notes" -- a publishing run refuses at version-check the sentences
#       release-notes.sh would refuse at the build's notes step.
sentence_case() {   # $1 = case, $2 = notes path under release-notes/, $3 = its text, $4 = the complaint
  selfdate_repo "$1"
  at 2026-11-24T12:00:00Z payload/x release-notes/20261124.1/changes/fine
  mkdir -p "$(dirname "$R/release-notes/$2")"
  printf '%s\n' "$3" > "$R/release-notes/$2"
  git -C "$R" add -A; git -C "$R" commit -qm "notes $2"
  chk 1 "release-notes/$2: $4 — release-notes.sh would refuse it" "$1" --product x --version 20261124.1 --sha HEAD --publishing yes
  chk 0 "not publishing" "$1, not publishing" --product x --version 20261124.1 --sha HEAD --publishing no
}
sentence_case longnote 20261124.1/changes/long "$(printf 'word %.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31)end." "32 words; at most 30 words"
sentence_case termnote 20261124.1/changes/term "The CI now passes." "internal term 'CI' is not allowed"
sentence_case anglenote 20261124.1/changes/angle "Accepts <tags> now." "contains formatting character '<'"
sentence_case rebuildnote 20261124.1/rebuild "rebuild everything" "must end with '.', '!' or '?'"
sentence_case noticenote notice "Uses the shipyard updater." "internal term 'shipyard' is not allowed"

selfdate_repo shipyardword
at 2026-11-24T12:00:00Z payload/x
mkdir -p "$R/release-notes/20261124.1/changes"
echo "The shipyard updater relaunches cleanly." > "$R/release-notes/20261124.1/changes/word"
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

port_repo pinsonly "- port" UPSTREAM_VERSION
at 2026-10-13T12:00:00Z components/zlib/version
chk 0 "check-release-version: ok — 1.2-mavericks.2" "pinsonly" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes
printf '## What changed\n\nthings\n' > "$w/bare-notes"
chk 1 "do not say what moved" "pinsonly, generated notes without markers" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/bare-notes"
printf '## Release 1.2-mavericks.2\n\n### What changed\n\n- Rebuilt the installed tools.\n\n### Build ingredients\n\nChanged since 1.2-mavericks.1:\n\n- **zlib**: 1.2 -> 1.3\n' > "$w/ingr-notes"
chk 0 "" "pinsonly, generated notes with Build ingredients" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/ingr-notes"
printf -- '### What changed\n\n- New upstream: Widget 1.3.\n' > "$w/up-notes"
chk 1 "do not say what moved" "an ingredient-only release cannot substitute a new-upstream marker" \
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
printf '## What changed\n\n### Pinned actions\n\n- actions/checkout: v4.1.1 → v9.2.0\n' > "$w/false-action"
chk 1 "do not say what moved" "a fabricated action version is not evidence of the actual move" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/false-action"
printf '## What changed\n\n### Pinned actions\n\n- Mavergreen/shipyard: v1 → v2\n- actions/checkout: v4.1.1 → v4.2.0\n' > "$w/act-notes"
chk 0 "" "actionbump, generated notes with Pinned actions" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/act-notes"
chk 1 "do not say what moved" "actionbump, generated notes without markers" \
  --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes --notes-file "$w/bare-notes"

action_repo actionlogic
wf "4567def # v4.2.0" "make check" v1 ""
bump "bump checkout, and test too"
chk 1 "no release notes for 1.2-mavericks.2 — add release-notes/1.2-mavericks.2/changes/<slug> (.github/ changed other than an action's ref since 1.2-mavericks.1: .github/workflows/ci.yml)" \
  "actionlogic" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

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
chk 1 ".github/ changed other than an action's ref" "workflowonly" --product x --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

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
at 2026-10-13T12:00:00Z src/main.c release-notes/1.2-mavericks.2/changes/x
chk 1 "release-notes/w/1.2-mavericks.2/changes/<slug>" "nested" --product w --version 1.2-mavericks.2 --sha HEAD --mode local --publishing yes

semver_repo() {   # $1 = case
  empty "$1"
  at 2026-10-12T12:00:00Z src/main.c
  decl "- semver"
  git -C "$R" tag v1.2.5
}

semver_repo next
at 2026-10-13T12:00:00Z src/main.c release-notes/v1.3.0/changes/feature
mkdir -p "$R/release-notes/next"
printf 'minor\n' > "$R/release-notes/next/kind"
git -C "$R" add release-notes
git -C "$R" commit -qm "kind"
chk 1 "release-notes/next is still there — rename it to release-notes/v1.3.0" "next" --product x --version v1.3.0 --sha HEAD --publishing yes

semver_repo semverkind
at 2026-10-13T12:00:00Z src/main.c release-notes/v1.2.6/changes/fix
chk 1 "semver release v1.2.6 has no kind — write major, minor or patch to release-notes/v1.2.6/kind" "semverkind" \
  --product x --version v1.2.6 --sha HEAD --publishing yes
chk 0 "" "semverkind, not publishing" --product x --version v1.2.6 --sha HEAD --publishing no

# spec: scripts/check-release-version.sh -- the publish boundary requires promotion out of next and a committed semver kind.
printf 'patch\n' > "$R/release-notes/v1.2.6/kind"
chk 1 "semver kind must be committed" "untracked kind is not release evidence" \
  --product x --version v1.2.6 --sha HEAD --publishing yes
git -C "$R" add release-notes/v1.2.6/kind
git -C "$R" commit -qm 'commit patch kind'
chk 0 "committed notes" "the committed patch kind is accepted" \
  --product x --version v1.2.6 --sha HEAD --publishing yes
printf 'patch  \n' > "$R/release-notes/v1.2.6/kind"
chk 1 "semver kind differs from the commit" "dirty kind cannot be release evidence" \
  --product x --version v1.2.6 --sha HEAD --publishing yes

counter_repo nextlink
at 2026-10-13T12:00:00Z release-notes/v1.0.921/changes/fix
ln -s missing "$R/release-notes/next"
chk 1 "release-notes/next is still there" "a broken next symlink still requires disposition" \
  --product x --version v1.0.921 --sha HEAD --publishing yes

ships() {   # $1 = yes or no, $2 = what it proves; further args, run in $R
  _want="$1"; _why="$2"; shift 2
  _rc=0; (cd "$R" && sh "$C" --shipping --product x --sha HEAD "$@") >"$w/out" 2>&1 || _rc=$?
  [ "$_rc" = 0 ] && [ "$(cat "$w/out")" = "$_want" ] || { echo "FAIL: $_why: want '$_want' and exit 0, got exit $_rc"; sed 's/^/    | /' "$w/out"; exit 1; }
}

counter_repo shipreadme
at 2026-10-13T12:00:00Z README.md
ships no "a README-only push does not ship"
at 2026-10-13T13:00:00Z tests/a-test.sh release-notes/v1.0.921/changes/x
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
chk 1 "no release notes for 1.2-mavericks.1 — add release-notes/1.2-mavericks.1/changes/<slug> (a first release)" "first" \
  --product x --version 1.2-mavericks.1 --sha HEAD --mode local --publishing yes

# spec: scripts/check-release-version.sh -- unreadable history differs from a successfully observed nonshipping comparison.
counter_repo unreadable
GIT_REAL=$(command -v git);export GIT_REAL
mkdir "$w/diff-reader"
cat > "$w/diff-reader/git" <<'EOF'
#!/bin/sh
for arg do [ "$arg" != diff ] || exit 74;done
exec "$GIT_REAL" "$@"
EOF
chmod +x "$w/diff-reader/git"
PATH="$w/diff-reader:$PATH" chk 2 "could not inspect shipping changes" "diff failure cannot become no" \
  --product x --sha HEAD --shipping

sh "$here/../scripts/policy-check.sh" --list > "$w/list"
for id in notes-files notes-next-resolved semver-kind nonshipping-no-publish;do
 awk -F '\t' -v id="$id" '$1==id && $2=="implemented" {n++} END{exit n!=1}' "$w/list" ||
  { echo "FAIL: release gate coverage missing $id";exit 1; }
done
echo "check-release-version-test: ok"
