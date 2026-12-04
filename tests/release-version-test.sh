#!/bin/sh
# platform: host-agnostic
# spec: SKILL.md "Versioning" -- release-version.sh is the one step every release takes its version
#       from; --previous is the newest tag of the scheme's shape merged into the ref.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/release-version.sh"
SU="$here/../scripts/self-upstream-version.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/release-version-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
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
    n=$((n + 1)); echo "$n" >> "$R/$_p"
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

want() {   # $1 = expected tag, $2 = what it proves; further args go to the script
  _want="$1"; _why="$2"; shift 2
  _rc=0; got="$(sh "$S" --root "$R" "$@" 2>"$w/err")" || _rc=$?
  [ "$_rc" = 0 ] || { echo "FAIL: $_why: exit $_rc"; sed 's/^/    | /' "$w/err"; exit 1; }
  [ "$got" = "$_want" ] || { echo "FAIL: $_why: got '$got', want '$_want'"; sed 's/^/    | /' "$w/err"; exit 1; }
}

oneline() {   # the last run's stderr is exactly one release-version line
  [ "$(wc -l < "$w/err" | tr -d ' ')" = 1 ] || { echo "FAIL: stderr must be one line"; sed 's/^/    | /' "$w/err"; exit 1; }
  case "$(cat "$w/err")" in "release-version: $got: "*) : ;; *) echo "FAIL: stderr must start 'release-version: $got: ': $(cat "$w/err")"; exit 1 ;; esac
}

stderr_has() {
  grep -qF -- "$1" "$w/err" || { echo "FAIL: stderr lacks '$1'"; sed 's/^/    | /' "$w/err"; exit 1; }
}

fails() {   # $1 = exit code, $2 = text the output must contain, $3 = what it proves; further args to the script
  _code="$1"; _text="$2"; _why="$3"; shift 3
  _rc=0; sh "$S" "$@" >"$w/out" 2>&1 || _rc=$?
  [ "$_rc" = "$_code" ] || { echo "FAIL: $_why: want exit $_code, got $_rc"; sed 's/^/    | /' "$w/out"; exit 1; }
  grep -qF -- "$_text" "$w/out" || { echo "FAIL: $_why: output lacks '$_text'"; sed 's/^/    | /' "$w/out"; exit 1; }
}

empty port1
at 2026-10-12T12:00:00Z src/main.c
decl "- port"
upstream UPSTREAM_VERSION 1.2
want 1.2-mavericks.1 "port, no tags, auto" --product x --mode auto
oneline
want 1.2-mavericks.1 "metadata keeps stdout and records the existing new-upstream decision" --product x --mode auto --metadata-out "$w/new-upstream.meta"
sh "$here/../scripts/policy/format.sh" validate "$w/new-upstream.meta"
awk -F '\t' '$1=="identity" {v[$2]=$3} END{exit !(v["scope"]=="release-version-result" && v["version"]=="1.2-mavericks.1" && v["release"]=="yes")}' "$w/new-upstream.meta"
printf 'preserve\n' > "$w/existing.meta"
_rc=0;sh "$S" --root "$R" --product x --metadata-out "$w/existing.meta" > "$w/meta-out" 2> "$w/meta-error" || _rc=$?
[ "$_rc" = 2 ] && [ ! -s "$w/meta-out" ] && [ "$(cat "$w/existing.meta")" = preserve ] || { echo 'FAIL: sidecar overwrote existing output or returned a version on error';exit 1; }
# spec: scripts/release-version.sh -- Invalid opt-in arguments never print a version or leave a partial sidecar.
for meta_case in empty previous missing-parent;do
  case "$meta_case" in
    empty)set -- --metadata-out '';;
    previous)set -- --metadata-out "$w/previous.meta" --previous;;
    missing-parent)set -- --metadata-out "$w/absent/result.meta";;
  esac
  _rc=0;sh "$S" --root "$R" --product x "$@" > "$w/meta-out" 2> "$w/meta-error" || _rc=$?
  [ "$_rc" = 2 ] && [ ! -s "$w/meta-out" ] && [ ! -e "$w/previous.meta" ] || { echo "FAIL: invalid metadata argument $meta_case returned $_rc or produced output";exit 1; }
done
# spec: scripts/release-version.sh -- Exercise the producer boundary using a private helper tree, leaving production helpers untouched.
mkdir "$w/helper-copy"
cp -R "$here/../scripts/." "$w/helper-copy/"
for bad_release in absent duplicate duplicate-empty invalid;do
  case "$bad_release" in
    absent)printf "printf 'FULL=1.2-mavericks.1\\n'\n" > "$w/helper-copy/version.sh";;
    duplicate)printf "printf 'FULL=1.2-mavericks.1\\nRELEASE=yes\\nRELEASE=yes\\n'\n" > "$w/helper-copy/version.sh";;
    duplicate-empty)printf "printf 'FULL=1.2-mavericks.1\\nRELEASE=yes\\nRELEASE=\\n'\n" > "$w/helper-copy/version.sh";;
    invalid)printf "printf 'FULL=1.2-mavericks.1\\nRELEASE=maybe\\n'\n" > "$w/helper-copy/version.sh";;
  esac

  sh "$w/helper-copy/release-version.sh" --root "$R" --product x > "$w/meta-out" 2> "$w/meta-error"
  [ "$(cat "$w/meta-out")" = 1.2-mavericks.1 ] || exit 1
  _rc=0;sh "$w/helper-copy/release-version.sh" --root "$R" --product x --metadata-out "$w/$bad_release.meta" > "$w/meta-out" 2> "$w/meta-error" || _rc=$?
  [ "$_rc" = 1 ] && [ ! -s "$w/meta-out" ] && [ ! -e "$w/$bad_release.meta" ] || { echo "FAIL: $bad_release RELEASE result accepted or left output";exit 1; }
  grep 'one valid RELEASE decision' "$w/meta-error" >/dev/null || exit 1
done
printf "printf 'FULL=20221003.1\\nRELEASE=yes\\n'\n" > "$w/helper-copy/version.sh"
_rc=0;sh "$w/helper-copy/release-version.sh" --root "$R" --product x --metadata-out "$w/mismatched-kind.meta" > "$w/meta-out" 2> "$w/meta-error" || _rc=$?
[ "$_rc" = 1 ] && [ ! -s "$w/meta-out" ] && [ ! -e "$w/mismatched-kind.meta" ] || { echo "FAIL: port accepted the own-product version shape";exit 1; }
grep 'version does not match declared scheme port' "$w/meta-error" >/dev/null
want 1.2-mavericks.1 "port, no tags, local" --product x --mode local
[ ! -e "$R/VERSION" ] || { echo "FAIL: port must not write VERSION"; exit 1; }

empty port2
at 2026-10-12T12:00:00Z src/main.c
decl "- port"
upstream UPSTREAM_VERSION 1.2
git -C "$R" tag 1.2-mavericks.1
git -C "$R" tag 1.2-mavericks.2
want 1.2-mavericks.2 "port, auto keeps the current N" --product x --mode auto
want 1.2-mavericks.2 "metadata records no release from existing auto result" --product x --mode auto --metadata-out "$w/current-upstream.meta"
awk -F '\t' '$1=="identity" && $2=="release" && $3=="no" {ok=1} END{exit !ok}' "$w/current-upstream.meta"
want 1.2-mavericks.3 "metadata records deliberate local release result" --product x --mode local --metadata-out "$w/local-release.meta"
awk -F '\t' '$1=="identity" && $2=="release" && $3=="yes" {ok=1} END{exit !ok}' "$w/local-release.meta"
want 1.2-mavericks.3 "port, local takes N+1" --product x --mode local
want 1.2-mavericks.2 "port --previous is the newest tag" --product x --mode local --previous

empty dateport
at 2026-10-12T12:00:00Z src/main.c
decl "- port"
upstream UPSTREAM_VERSION 20221003
want 20221003-mavericks.1 "an upstream date remains a port version" --product x --mode auto
decl "- self-upstream-date"
want 20261012.1 "an own product ignores external date spelling and derives its own date" --product x

empty portfile
at 2026-10-12T12:00:00Z src/main.c
decl "- rt: port rt/UPSTREAM_VERSION"
upstream rt/UPSTREAM_VERSION 6.3
want 6.3-mavericks.1 "port reads the declared upstream file" --product rt --mode local

empty portderived
at 2026-10-12T12:00:00Z src/main.c
decl "- port"
mkdir -p "$R/build"
printf '#!/bin/sh\necho executed > "$MAVERICKS_ROOT/derived-executed"\necho 9.9 > "$MAVERICKS_ROOT/UPSTREAM_VERSION"\n' > "$R/build/derive-upstream-version.sh"
git -C "$R" add build
git -C "$R" commit -qm "derive"
# spec: scripts/release-version.sh -- pure planning cannot run a product recipe or rewrite a prepared version input.
printf '8.8\n' > "$R/UPSTREAM_VERSION"
want 8.8-mavericks.1 "no-derive reads prepared data without running the tracked recipe" --product x --mode local --no-derive
[ "$(cat "$R/UPSTREAM_VERSION")" = 8.8 ] || { echo 'FAIL: no-derive rewrote prepared version input';exit 1; }
[ ! -e "$R/derived-executed" ] || { echo 'FAIL: prepared mode executed product hook';exit 1; }
rm "$R/UPSTREAM_VERSION"
_rc=0; sh "$S" --root "$R" --product x --no-derive > "$w/pure-out" 2> "$w/pure-error" || _rc=$?
[ "$_rc" = 1 ] && [ ! -s "$w/pure-out" ] && [ ! -e "$R/UPSTREAM_VERSION" ] || { echo 'FAIL: no-derive failed to refuse missing prepared input without running the recipe';exit 1; }
grep 'prepared upstream input UPSTREAM_VERSION is missing' "$w/pure-error" >/dev/null || { echo 'FAIL: missing prepared input had no clear diagnosis';cat "$w/pure-error";exit 1; }
[ ! -e "$R/derived-executed" ] || { echo 'FAIL: missing-input planner mode executed product hook';exit 1; }
_rc=0;sh "$S" --root "$R" --product x --no-derive --metadata-out "$w/missing-input.meta" > "$w/meta-out" 2> "$w/meta-error" || _rc=$?
[ "$_rc" = 1 ] && [ ! -s "$w/meta-out" ] && [ ! -e "$w/missing-input.meta" ] && [ ! -e "$R/derived-executed" ] || { echo 'FAIL: failed version resolution produced a sidecar or ran a hook';exit 1; }
want 9.9-mavericks.1 "port runs the tracked derive script when the upstream file is untracked" --product x --mode local
oneline
[ ! -e "$R/VERSION" ] || { echo "FAIL: port must not write VERSION"; exit 1; }
[ -f "$R/derived-executed" ] || { echo 'FAIL: default mode stopped executing its derivation hook';exit 1; }
rm "$R/derived-executed"
mkdir -p "$R/scripts"
git -C "$R" mv build/derive-upstream-version.sh scripts/derive-upstream-version.sh
git -C "$R" commit -qm 'use fallback derivation location'
printf '7.7\n' > "$R/UPSTREAM_VERSION"
want 7.7-mavericks.1 "no-derive skips fallback product recipe too" --product x --mode local --no-derive
[ ! -e "$R/derived-executed" ] || { echo 'FAIL: planner mode executed fallback product hook';exit 1; }

mkdir -p "$w/stub"
cp "$here/../scripts/"*.sh "$w/stub/"
cp -R "$here/../scripts/lib" "$w/stub/lib"
mkdir -p "$w/stub/policy/rules"
cp "$here/../scripts/policy/rules/versioning.sh" "$w/stub/policy/rules/"
printf '#!/bin/sh\nexit 0\n' > "$w/stub/version.sh"
_rc=0; sh "$w/stub/release-version.sh" --root "$w/port1" --product x >"$w/out" 2>&1 || _rc=$?
[ "$_rc" = 1 ] || { echo "FAIL: an empty FULL= must exit 1, got $_rc"; exit 1; }
grep -qF "x: version.sh printed no FULL=" "$w/out" || { echo "FAIL: empty FULL= message"; cat "$w/out"; exit 1; }

empty selfdate
at 2026-10-12T12:00:00Z src/main.c
decl "- self-upstream-date"
git -C "$R" tag 20261012.3
at 2026-10-19T12:00:00Z src/x.c
expect="$(sh "$SU" --root "$R" 2>/dev/null)"
want "$expect" "self-upstream-date is self-upstream-version.sh's answer" --product x
oneline
want 20261012.3 "self-upstream-date --previous" --product x --previous

empty datesemver
at 2026-10-12T12:00:00Z src/main.c
decl "- date-semver"
git -C "$R" tag v0.0.20261012.1
at 2026-10-19T12:00:00Z components/golang/version
want v0.0.20261012.2 "date-semver, ingredient-only" --product x
oneline
want v0.0.20261012.1 "date-semver --previous" --product x --previous

empty counter
at 2026-10-12T12:00:00Z src/main.c
decl "- counter"
upstream UPSTREAM_VERSION 1.0
git -C "$R" tag v1.0.916
git -C "$R" tag v1.0.920
git -C "$R" tag v1
want v1.0.921 "counter is one past the largest N" --product x
oneline
stderr_has v1.0.920
want v1.0.920 "counter --previous" --product x --previous
upstream UPSTREAM_VERSION 1.1
want v1.1.1 "counter restarts when the line changes" --product x
want v1.0.920 "counter --previous crosses lines" --product x --previous
upstream UPSTREAM_VERSION 1.0.3
fails 1 UPSTREAM_VERSION "counter refuses a three-part line" --root "$R" --product x

empty counternotmerged
at 2026-10-12T12:00:00Z src/main.c
decl "- counter"
upstream UPSTREAM_VERSION 1.0
git -C "$R" tag v1.0.920
git -C "$R" checkout -q -b side
at 2026-10-13T12:00:00Z src/side.c
git -C "$R" tag v1.0.950
git -C "$R" checkout -q -
want v1.0.921 "counter ignores tags not merged into the ref" --product x

for f in port1 counter selfdate; do
  rm -rf "$w/shallow-$f"
  git clone -q --depth 1 "file://$w/$f" "$w/shallow-$f"
  fails 2 "fetch-depth: 0" "a shallow $f clone is refused" --root "$w/shallow-$f" --product x
done

R="$w/counter"
fails 2 "must be HEAD" "--ref not HEAD for a tree-reading scheme" --root "$R" --product x --ref HEAD~1
fails 2 "not a revision" "unknown ref" --root "$R" --product x --ref nonesuch
fails 2 "usage:" "no --product" --root "$R"
fails 2 "not a git repository" "not a repo" --root "$w" --product x

empty nodecl
at 2026-10-12T12:00:00Z src/main.c
fails 1 "declares no versioning scheme" "no declaration" --root "$R" --product x

kind() {   # $1 = path under release-notes/, $2 = file text (printf format), committed in $R
  mkdir -p "$(dirname "$R/release-notes/$1")"
  printf "$2" > "$R/release-notes/$1"
  git -C "$R" add release-notes
  git -C "$R" commit -qm "kind $1"
}

semver_repo() {   # $1 = case, $2 = tag or empty
  empty "$1"
  at 2026-10-12T12:00:00Z src/main.c
  decl "- semver"
  [ -z "$2" ] || git -C "$R" tag "$2"
}

semver_repo semverminor v1.2.5
kind v1.3.0/kind 'minor\n'
want v1.3.0 "semver takes the minor step from v1.2.5's committed kind" --product x
oneline

semver_repo semvernext v1.2.5
kind next/kind 'major\n'
want v2.0.0 "semver reads next/kind" --product x
stderr_has "rename release-notes/next to release-notes/v2.0.0"
want v1.2.5 "semver --previous is the newest semver tag" --product x --previous

semver_repo semverwrongdir v1.2.5
kind v1.3.0/kind 'patch\n'
fails 1 "the patch step is v1.2.6" "a kind whose step is not its directory" --root "$R" --product x
grep -qF "release-notes/v1.3.0/kind says patch, but v1.3.0 is the minor step from v1.2.5" "$w/out" || { echo "FAIL: wrong-dir message"; cat "$w/out"; exit 1; }

semver_repo semverbare 1.2.5
kind next/kind 'patch\n'
want 1.2.6 "semver keeps a bare baseline bare" --product x

semver_repo semverfirst ""
kind next/kind 'minor\n'
want v0.1.0 "semver with no tags starts from v0.0.0" --product x

semver_repo semvernone v1.2.5
want v1.2.6 "semver with no kind is the patch step" --product x
stderr_has "no kind declared"
stderr_has "a publishing run refuses it"

semver_repo semvercrlf v1.2.5
kind next/kind 'minor\r\n'
want v1.3.0 "semver trims CR from the kind" --product x

semver_repo semverbadkind v1.2.5
kind next/kind 'Minor\n'
fails 1 "major, minor or patch" "semver refuses a kind that is not one lowercase word" --root "$R" --product x

semver_repo semvertwo v1.2.5
kind next/kind 'patch\n'
kind v1.3.0/kind 'minor\n'
fails 1 "release-notes/next/kind" "semver names every kind it found" --root "$R" --product x
grep -qF "release-notes/v1.3.0/kind" "$w/out" || { echo "FAIL: second kind not named"; cat "$w/out"; exit 1; }

semver_repo semvernest v1.2.5
kind w/v1.3.0/kind 'minor\n'
want v1.3.0 "semver reads release-notes/<short>/ when it exists" --product w


# spec: scripts/release-version.sh -- an unreadable tag query is never an empty release history.
mkdir "$w/tag-reader"
REAL_VERSION_GIT=$(command -v git);export REAL_VERSION_GIT
cat > "$w/tag-reader/git" <<'STUB_GIT'
#!/bin/sh
for arg do
  [ "$arg" != --merged ] || exit 74
done
exec "$REAL_VERSION_GIT" "$@"
STUB_GIT
chmod +x "$w/tag-reader/git"
PATH="$w/tag-reader:$PATH" fails 2 "could not read merged release tags" "semver cannot derive against unknown history" --root "$R" --product w
PATH="$w/tag-reader:$PATH" fails 2 "could not read merged release tags" "previous cannot treat a failed read as no baseline" --root "$w/port1" --product x --previous

printf 'release-version-test: ok\nPASS: release-version\n'
