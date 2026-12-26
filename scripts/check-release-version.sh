#!/bin/sh
# platform: host-agnostic
#   usage: check-release-version.sh --product SHORT --version V --sha SHA --publishing yes|no
#                                   [--mode auto|local] [--root DIR] [--notes-file FILE]
#                                   [--if-merged-publishes yes|no]
#          Exit 0 passes, 1 refuses, 2 is a usage or checkout error. In order:
#            1. --publishing is yes or no, --mode auto or local, and the checkout at DIR is SHA.
#               A publishing run's GITHUB_REF, when set, is refs/heads/main.
#            2. V is the version release-version.sh derives (D) under MODE, else it says why D differs,
#               and names the --mode to pass when the other mode derives V.
#            3. --publishing no passes here, after step 5's notes-directory, edited-entry and note-name
#               checks: notes are only required of a publishing run. On a pull_request (GITHUB_EVENT_NAME)
#               steps 6 to 8 run too, and a refusal there is a ::warning:: and exit 0.
#               --if-merged-publishes (only with --publishing no; pass --version and --mode from
#               release-decision.sh --as-main) replaces that warning, on any event: yes runs steps 4 to 8
#               as a publish would, and a refusal fails, saying "merging this publishes D"; no passes once
#               step 7's sentences pass ("merging this does not publish").
#               as-main shadow: on a pull_request without it, a ::notice:: or ::warning:: line
#               "as-main-shadow verdict=would-pass|would-fail|unknown [version=V] reason=..." says what yes
#               or no would have answered, from release-decision.sh --as-main when a workflow under
#               DIR/.github/workflows names it (else unknown: "no as-main decision for this repo"). It never
#               changes the exit; as-main-shadow-report.sh counts these lines across the family.
#            4. A publishing run's D is not a tag on another commit: that release is already out.
#            5. No directory under NR (NR is release-notes/, or release-notes/SHORT/ when that exists) names
#               a version that is not a tag: move its entries into NR/next/. NR/next/'s entries for this
#               release are those added since --previous (release-notes-entries.sh), and none it already
#               shipped was edited.
#            6. semver: one of them is kind.
#            7. Each of them under changes/, rebuild, and NR/notice
#               passes check-release-sentence.sh, as release-notes.sh requires (shipyard may say
#               shipyard).
#            8. One of them is changes/<slug>, <slug> [a-z0-9-]+, or only pins moved since --previous
#               (no own code, nothing in shipyard's .github/ but action refs, a pin or an action ref, and FILE,
#               when given, has "### Build ingredients", "### Pinned actions" or "- New upstream: ").
#               The pins are own-code-pathspecs.sh --pins, less any upstream outside port (a
#               counter's line is no upstream bump); a "path:KEY" pin file from ingredient-pins.sh
#               is a pin only when its diff changes literal KEY=VALUE lines alone.
#            9. Prints "check-release-version: ok — D" and why it passed.
#   usage: check-release-version.sh --shipping --product SHORT --sha SHA [--mode auto|local] [--root DIR]
#          Prints yes when something ships changed since --previous (or there is none), else no; when
#          the derived version is already a tag on an earlier commit merged into SHA, that tag is the
#          base instead (a retry on the tagged commit itself still ships):
#          top-level *.md, tests/**, release-notes/** and the self-upstream-exclude globs ship nothing.
#          A push that ships nothing does not publish.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Versioning"
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes"
# spec: tests/check-release-version-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"

usage() {
  echo "usage: check-release-version.sh --product SHORT --version V --sha SHA --publishing yes|no [--mode auto|local] [--root DIR] [--notes-file FILE] [--if-merged-publishes yes|no]" >&2
  echo "       check-release-version.sh --shipping --product SHORT --sha SHA [--mode auto|local] [--root DIR]" >&2
  exit 2
}
ADVISE=no
refuse() {
  if [ "$ADVISE" = merge-skips ]; then
    echo "check-release-version: ok — $V (merging this does not publish, so notes are not required)"
    exit 0
  fi
  [ "$IF_MERGED" != yes ] || set -- "$1 — merging this publishes ${D:-$V}"
  if [ "$ADVISE" = yes ]; then
    echo "::warning title=release notes::check-release-version: $1 (main's release after this merges refuses it)"
    exit 0
  fi
  echo "check-release-version: $1" >&2; exit 1
}
# spec: tests/check-release-version-test.sh "prsentence" -- a note that is there but that release-notes.sh
#       would refuse fails a pull request too: unlike a missing note, nothing about the merge excuses it
refuse_always() { ADVISE=no; refuse "$1"; }

ROOT="."; MODE="auto"; PRODUCT=""; V=""; SHA=""; PUBLISHING=""; NOTES=""; SHIPPING=no; IF_MERGED=""
while [ $# -gt 0 ]; do
  case "$1" in
    --product) [ $# -ge 2 ] || usage; PRODUCT="$2"; shift 2 ;;
    --version) [ $# -ge 2 ] || usage; V="$2"; shift 2 ;;
    --sha) [ $# -ge 2 ] || usage; SHA="$2"; shift 2 ;;
    --publishing) [ $# -ge 2 ] || usage; PUBLISHING="$2"; shift 2 ;;
    --mode) [ $# -ge 2 ] || usage; MODE="$2"; shift 2 ;;
    --root) [ $# -ge 2 ] || usage; ROOT="${2%/}"; shift 2 ;;
    --notes-file) [ $# -ge 2 ] || usage; NOTES="$2"; shift 2 ;;
    --shipping) SHIPPING=yes; shift ;;
    --if-merged-publishes) [ $# -ge 2 ] || usage; IF_MERGED="$2"; shift 2 ;;
    *) echo "check-release-version: unknown option $1" >&2; usage ;;
  esac
done
[ -n "$PRODUCT" ] && [ -n "$SHA" ] || usage
if [ "$SHIPPING" = yes ]; then
  [ -z "$V$PUBLISHING$NOTES" ] || { echo "check-release-version: --shipping takes no --version, --publishing or --notes-file" >&2; usage; }
else
  [ -n "$V" ] || usage
  case "$PUBLISHING" in yes|no) : ;; *) echo "check-release-version: --publishing must be yes or no, got '$PUBLISHING'" >&2; usage ;; esac
fi
case "$MODE" in auto|local) : ;; *) echo "check-release-version: --mode must be auto or local, got '$MODE'" >&2; usage ;; esac
if [ -n "$IF_MERGED" ]; then
  [ "$PUBLISHING" = no ] || { echo "check-release-version: --if-merged-publishes goes with --publishing no: a run that publishes is held to its notes already" >&2; usage; }
  case "$IF_MERGED" in yes|no) : ;; *) echo "check-release-version: --if-merged-publishes must be yes or no, got '$IF_MERGED'" >&2; usage ;; esac
fi
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a declared state, not an event" -- a release is cut only from main; an unset GITHUB_REF is a developer's shell
if [ "$PUBLISHING" = yes ] && [ -n "${GITHUB_REF:-}" ] && [ "$GITHUB_REF" != refs/heads/main ]; then
  refuse "$GITHUB_REF is not refs/heads/main, and only main publishes — dispatch the release on main"
fi
if [ -n "$NOTES" ] && [ ! -f "$NOTES" ]; then
  echo "check-release-version: --notes-file $NOTES does not exist" >&2
  exit 2
fi

# spec: tests/check-release-version-test.sh "shadow" -- before pull requests whose merge publishes fail, each says
#       what it would have answered, so the family can count would-be reds before any repo opts in
if [ "$PUBLISHING" = no ] && [ -z "$IF_MERGED" ] && [ "${GITHUB_EVENT_NAME:-}" = pull_request ]; then
  shadow() { printf '::%s title=as-main shadow::as-main-shadow verdict=%s\n' "$1" "$2"; }
  _sw="$(mktemp -d "${TMPDIR:-/tmp}/check-release-version-shadow.XXXXXX")"
  # spec: tests/check-release-version-test.sh "deliberate-publish" -- a declared deliberate-publish is decided: its merge never
  #       publishes, so it would pass, whether or not a workflow asks release-decision.sh
  if sh "$SELF/deviations.sh" "$ROOT" 2>/dev/null | awk '$1 == "deliberate-publish" { f = 1 } END { exit !f }'; then
    shadow notice "would-pass reason=deliberate-publish: a merge never publishes"
  elif ! grep -qs 'release-decision\.sh' "$ROOT"/.github/workflows/*.yml "$ROOT"/.github/workflows/*.yaml; then
    shadow warning "unknown reason=no as-main decision for this repo"
  elif ! (cd "$ROOT" && sh "$SELF/release-decision.sh" --product "$PRODUCT" ${GITHUB_REPOSITORY:+--repo "$GITHUB_REPOSITORY"} --as-main) \
      > "$_sw/decision" 2> "$_sw/err"; then
    # spec: tests/check-release-version-test.sh "a step with no token" -- the family's scripts print a "name: " headline
    #       with indented detail under it, so the reason is the last headline and its first detail line, else the tail
    _why="$(awk '/^[a-z][a-z0-9-]*: / { h = $0; d = ""; next }
      h != "" && d == "" && /^[ \t]/ { d = $0; sub(/^[ \t]+/, "", d) }
      END { if (h == "") exit 1; if (d != "") h = h " (" d ")"; print h }' "$_sw/err")" || _why="$(tail -n 1 "$_sw/err")"
    shadow warning "unknown reason=$_why"
  else
    _av="$(sed -n 's/^as_main_version=//p' "$_sw/decision")"; _am="$(sed -n 's/^as_main_mode=//p' "$_sw/decision")"
    _ar="$(sed -n 's/^as_main_reason=//p' "$_sw/decision")"
    if [ "$(sed -n 's/^as_main_publish=//p' "$_sw/decision")" != yes ]; then
      shadow notice "would-pass version=$_av reason=merging this does not publish ($_ar)"
    else
      _rc=0
      GITHUB_EVENT_NAME=pull_request sh "$SELF/check-release-version.sh" --product "$PRODUCT" --version "$_av" --sha "$SHA" \
        --publishing no --mode "$_am" --root "$ROOT" ${NOTES:+--notes-file "$NOTES"} --if-merged-publishes yes \
        > "$_sw/out" 2>&1 || _rc=$?
      _why="$(sed -n 's/^check-release-version: //p' "$_sw/out" | tail -n 1)"
      case "$_rc" in
        0) shadow notice "would-pass version=$_av reason=$(printf '%s' "$_why" | sed 's/^ok — [^ ]* (\(.*\))$/\1/')" ;;
        1) shadow warning "would-fail version=$_av reason=${_why% — merging this publishes *}" ;;
        *) shadow warning "unknown version=$_av reason=$_why" ;;
      esac
    fi
  fi
  rm -rf "$_sw"
fi

# platform: these variables turn the :(exclude,glob) pathspec magic off.
unset GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS
head="$(git -C "$ROOT" rev-parse --verify -q HEAD 2>/dev/null)" || {
  echo "check-release-version: $ROOT is not a git checkout with a commit" >&2
  exit 2
}
sha="$(git -C "$ROOT" rev-parse --verify -q "$SHA^{commit}" 2>/dev/null)" || sha=""
[ "$head" = "$sha" ] || {
  echo "check-release-version: the checkout at $ROOT is $head, not $SHA — check out the commit being released" >&2
  exit 2
}

_tmp="${TMPDIR:-/tmp}"
work="$(mktemp -d "${_tmp%/}/check-release-version.XXXXXX")"; trap 'rm -rf "$work"' EXIT

rv() { sh "$SELF/release-version.sh" --product "$PRODUCT" --root "$ROOT" --mode "$MODE" "$@"; }

if [ "$SHIPPING" = yes ]; then
  _rc=0; rv --previous > "$work/b" 2>"$work/err" || _rc=$?
  [ "$_rc" = 0 ] || { sed 's/^/check-release-version: /' "$work/err" >&2; exit 2; }
  B="$(cat "$work/b")"
  _d="$(rv 2>/dev/null)" || _d=""
  if [ -n "$_d" ] && git -C "$ROOT" merge-base --is-ancestor "refs/tags/$_d" "$sha" 2>/dev/null \
     && [ "$(git -C "$ROOT" rev-parse "refs/tags/$_d^{commit}")" != "$(git -C "$ROOT" rev-parse "$sha^{commit}")" ]; then B="$_d"; fi
  [ -n "$B" ] || { echo yes; exit 0; }
  sh "$SELF/deviations.sh" "$ROOT" > "$work/devs" || exit 2
  set -- . ':(exclude,glob)*.md' ':(exclude,glob)tests/**' ':(exclude,glob)release-notes/**'
  while read -r _check _glob _; do
    if [ "$_check" = self-upstream-exclude ]; then set -- "$@" ":(exclude,glob)$_glob"; fi
  done < "$work/devs"
  if [ -n "$(git -C "$ROOT" diff --no-renames --name-only "refs/tags/$B" "$sha" -- "$@")" ]; then echo yes; else echo no; fi
  exit 0
fi

_rc=0; rv > "$work/d" 2>"$work/why" || _rc=$?
if [ "$_rc" != 0 ]; then
  sed 's/^/check-release-version: /' "$work/why" >&2
  exit 1
fi
D="$(cat "$work/d")"
why="$(tail -n 1 "$work/why")"; why="${why#"release-version: $D: "}"
_rc=0; rv --previous > "$work/b" 2>"$work/err" || _rc=$?
[ "$_rc" = 0 ] || { sed 's/^/check-release-version: /' "$work/err" >&2; exit 1; }
B="$(cat "$work/b")"

sh "$SELF/versioning.sh" --root "$ROOT" --product "$PRODUCT" > "$work/decl" || exit 1
scheme="$(cut -f1 "$work/decl")"
upfile="$(cut -f2 "$work/decl")"

pathspecs() {   # $1 = own or pins; writes $work/$1, the own-code pathspecs or the pin pathspecs
  if [ "$1" = own ]; then
    echo . > "$work/own"
    sh "$SELF/own-code-pathspecs.sh" --root "$ROOT" >> "$work/own" || refuse "own-code-pathspecs.sh refused $ROOT (it says why, above)"
    [ -z "$upfile" ] || printf ':(exclude,literal)%s\n' "$upfile" >> "$work/own"
  else
    sh "$SELF/own-code-pathspecs.sh" --root "$ROOT" --pins > "$work/pins" || refuse "own-code-pathspecs.sh --pins refused $ROOT (it says why, above)"
    if [ "$scheme" = port ]; then
      [ -z "$upfile" ] || printf ':(literal)%s\n' "$upfile" >> "$work/pins"
    else
      { echo UPSTREAM_VERSION; [ -z "$upfile" ] || echo "$upfile"
        sh "$SELF/declared-state.sh" "$ROOT" | awk -F'\t' '$1 == "upstream" { sub(/:.*/, "", $2); print $2 }'
      } | sed 's/^/:(exclude,literal)/' >> "$work/pins"
    fi
  fi
}

changed() {   # $1 = own or pins; prints the paths changed between B and SHA that $1's pathspecs match
  _list="$work/$1"; set --
  while IFS= read -r _s; do set -- "$@" "$_s"; done < "$_list"
  git -C "$ROOT" diff --no-renames --name-only "refs/tags/$B" "$sha" -- "$@"
}

literal_moves() {   # $1 = a path:KEY pin file; true when its diff between B and SHA changes only literal KEY=VALUE lines
  git -C "$ROOT" diff --no-color --no-ext-diff -U0 "refs/tags/$B" "$sha" -- ":(literal)$1" | awk '
    /^@@/ { h = 1; next }
    !h || !/^[-+]/ { next }
    {
      l = substr($0, 2); sub(/\r$/, "", l)
      if (l !~ /^[ \t]*(export[ \t]+)?[A-Z][A-Z0-9_]*=/ || l ~ /[$`]/) bad = 1
      v = l; sub(/^[^=]*=/, "", v); if (v !~ /[^= \t]/) bad = 1
    }
    END { exit bad }'
}

require_moves() {   # $1 = a go.mod; true when its diff between B and SHA changes only require lines' versions
  git -C "$ROOT" diff --no-color --no-ext-diff -U0 "refs/tags/$B" "$sha" -- ":(literal)$1" | awk '
    /^@@/ { h = 1; next }
    !h || !/^[-+]/ { next }
    {
      l = substr($0, 2); sub(/\r$/, "", l)
      if (l !~ /^[ \t]*(require[ \t]+)?[^ \t()]+[ \t]+v[0-9][^ \t]*([ \t]*\/\/[ \t]*indirect)?[ \t]*$/) bad = 1
    }
    END { exit bad }'
}

# spec: tests/check-release-version-test.sh "pinecho" -- a file a pin move regenerated (a golden listing
#       the new version, a test's derived digest) is not own code when every changed line differs from its
#       old one only by an old pin value turned new, or one 40+ hex digest turned another of the same length
echo_moves() {   # $1 = a path; true when its diff between B and SHA only echoes the pin values that moved
  [ -s "$work/pinold" ] || return 1
  git -C "$ROOT" diff --no-color --no-ext-diff -U0 "refs/tags/$B" "$sha" -- ":(literal)$1" | awk -v O="$work/pinold" -v N="$work/pinnew" '
    function tok(l, t,   n, s) {
      n = 0; s = ""
      while (match(l, /[A-Za-z0-9._+-]+/)) { s = s substr(l, 1, RSTART - 1) "\001"; t[++n] = substr(l, RSTART, RLENGTH); l = substr(l, RSTART + RLENGTH) }
      t[0] = s l; return n
    }
    function hex(x) { return length(x) >= 40 && x !~ /[^0-9a-f]/ }
    function flush(   i, j, n, m, a, b) {
      if (nm != np) bad = 1
      for (i = 1; i <= nm && !bad; i++) {
        n = tok(mi[i], a); m = tok(pl[i], b)
        if (n != m || a[0] != b[0]) { bad = 1; break }
        for (j = 1; j <= n; j++)
          if (a[j] != b[j] && !(a[j] in old && b[j] in new) && !(hex(a[j]) && hex(b[j]) && length(a[j]) == length(b[j]))) bad = 1
      }
      nm = np = 0
    }
    BEGIN { while ((getline x < O) > 0) old[x] = 1; while ((getline x < N) > 0) new[x] = 1 }
    /^@@/ { if (h) flush(); h = 1; next }
    !h { next }
    /^-/ { l = substr($0, 2); sub(/\r$/, "", l); mi[++nm] = l; next }
    /^\+/ { l = substr($0, 2); sub(/\r$/, "", l); pl[++np] = l; next }
    END { if (h) flush(); exit bad || !h }'
}

pinvalues() {   # writes $work/pinold and $work/pinnew: the tokens the moved pin files that are not own code lost and gained since B
  pathspecs pins
  set --
  while IFS= read -r _s; do
    if [ -n "$_s" ] && ! grep -qxF -- "$_s" "$work/owned.all"; then set -- "$@" ":(literal)$_s"; fi
  done <<EOF_PINS
$(changed pins)
EOF_PINS
  : > "$work/pinold"; : > "$work/pinnew"
  [ $# -gt 0 ] || return 0
  git -C "$ROOT" diff --no-color --no-ext-diff -U0 "refs/tags/$B" "$sha" -- "$@" | awk -v O="$work/pinold" -v N="$work/pinnew" '
    /^(---|\+\+\+) / { next }
    /^[-+]/ { l = substr($0, 2); while (match(l, /[A-Za-z0-9._+-]+/)) { w = substr(l, RSTART, RLENGTH); if (/^-/) m[w] = 1; else p[w] = 1; l = substr(l, RSTART + RLENGTH) } }
    END { for (w in m) if (!(w in p)) print w > O; for (w in p) if (!(w in m)) print w > N; close(O); close(N) }'
}

owned() {   # writes $work/owned: the own code changed between B and SHA, less each path:KEY pin file whose literal assignments alone moved, and each go.mod whose require versions alone moved
  pathspecs own
  changed own > "$work/owned.all"
  (cd "$ROOT" && sh "$SELF/ingredient-pins.sh") > "$work/ipins" || refuse "ingredient-pins.sh failed in $ROOT"
  : > "$work/owned"
  pinvalues
  while IFS= read -r _f; do
    if grep -q ":" "$work/ipins" && sed -n 's/:.*//p' "$work/ipins" | grep -qxF -- "$_f" && literal_moves "$_f"; then continue; fi
    # spec: tests/check-release-version-test.sh "gomodbump" -- a Renovate Go module bump releases on its own
    case "$_f" in go.mod|*/go.mod) if require_moves "$_f"; then continue; fi ;; esac
    if echo_moves "$_f"; then continue; fi
    printf '%s\n' "$_f" >> "$work/owned"
  done < "$work/owned.all"
}

dirs() {   # stdin = paths; prints their first components, "/" after a directory, sorted, five at most
  awk '{ i = index($0, "/"); print (i ? substr($0, 1, i) : $0) }' | LC_ALL=C sort -u | awk '
    NR <= 5 { out = out (NR > 1 ? ", " : "") $0 }
    NR == 6 { out = out ", …" }
    END { print out }'
}

if [ "$V" != "$D" ]; then
  reason="$why"
  case "$scheme" in
    self-upstream-date|date-semver)
      if [ -n "$B" ]; then
        owned
        set --
        while IFS= read -r _s; do set -- "$@" "$_s"; done < "$work/own"
        day="$(TZ=UTC git -C "$ROOT" log -1 --first-parent --date=format-local:%Y-%m-%d --format=%cd "refs/tags/$B..$sha" -- "$@")"
        if [ -s "$work/owned" ] && [ -n "$day" ]; then
          reason="own code changed on $day ($(dirs < "$work/owned"))"
        fi
      fi ;;
  esac
  other=local; [ "$MODE" = auto ] || other=auto
  _o="$(sh "$SELF/release-version.sh" --product "$PRODUCT" --root "$ROOT" --mode "$other" 2>/dev/null)" || _o=""
  if [ "$_o" = "$V" ]; then
    refuse "version $V but $reason: this release is $D under --mode $MODE, and $V under --mode $other — pass check-release-version.sh the --mode $other that release-version.sh used"
  fi
  refuse "version $V but $reason: this release is $D under --mode $MODE — release.yml must take its version from release-version.sh"
fi

nr="$ROOT/release-notes"; [ ! -d "$nr/$PRODUCT" ] || nr="$nr/$PRODUCT"
NR="${nr#"$ROOT"/}"

# spec: SKILL.md "Release notes" -- a release's notes are NR/next/'s entries added since B; a directory
#       named for a version is history, so one for a version not yet tagged is refused. Every run checks
#       this, publishing or not: release-notes.sh refuses the same in the build, so a feedback push
#       learns it here, on Linux, before any macOS job.
for _e in "$nr"/*; do
  [ -d "$_e" ] || continue
  _b="${_e##*/}"
  [ "$_b" != next ] || continue
  [ "$nr" = "$ROOT/release-notes" ] && sh "$SELF/product-name.sh" repo "$_b" >/dev/null 2>&1 && continue
  git -C "$ROOT" rev-parse -q --verify "refs/tags/$_b^{commit}" >/dev/null && continue
  refuse "$NR/$_b names $_b, which is not released — move its entries into $NR/next/ (mkdir -p $NR/next && git mv $NR/$_b/* $NR/next/ && rmdir $NR/$_b), where the release that ships them picks them up"
done
sh "$SELF/release-notes-entries.sh" --root "$ROOT" --notes "$NR" --base "$B" --rev "$sha" > "$work/entries" 2>"$work/err" \
  || refuse "$(sed -n '1s/^release-notes-entries: //p' "$work/err")"
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes" -- a note whose name the release skips is named, not reported as "no release notes"
# platform: grep reads [a-z] by collation under cs_CZ on 10.9, so a name check runs it as C (tests/sh-pattern-ranges-test.sh)
while IFS= read -r _e; do
  case "$_e" in
    changes/*) printf '%s\n' "${_e#changes/}" | LC_ALL=C grep -qxE '[a-z0-9-]+' \
      || refuse "$NR/next/$_e: a note's name must match [a-z0-9-]+, or the release skips it — git mv it to a lowercase name" ;;
  esac
done < "$work/entries"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes" -- a pull request learns what main's release will refuse: its notes are checked as a
#       publish would check them, on the merge commit: a missing note or kind is a warning (the merge may
#       not publish), a note release-notes.sh would refuse fails the job
if [ "$PUBLISHING" = no ]; then
  case "$IF_MERGED" in
    yes) ADVISE=no ;;
    no) ADVISE=merge-skips ;;
  esac
fi
if [ "$PUBLISHING" = no ] && [ -z "$IF_MERGED" ]; then
  if [ "${GITHUB_EVENT_NAME:-}" != pull_request ]; then
    echo "check-release-version: ok — $V (not publishing, so notes are not required)"
    exit 0
  fi
  ADVISE=yes
fi

if [ "$PUBLISHING" = yes ] || [ "$IF_MERGED" = yes ]; then
  _t="$(git -C "$ROOT" rev-parse -q --verify "refs/tags/$D^{commit}" 2>/dev/null)" || _t=""
  [ -z "$_t" ] || [ "$_t" = "$sha" ] \
    || refuse "$D is already tagged on another commit ($_t), so this run would republish a release — derive the next version with release-version.sh --mode local"
fi

# spec: tests/check-release-version-test.sh "semverpinonly" -- with no own code changed since B, only
#       ingredients moved, so there is no interface change to declare: the release is the patch step
if [ "$scheme" = semver ] && ! grep -qx kind "$work/entries" && { [ -z "$B" ] || { owned; [ -s "$work/owned" ]; }; }; then
  refuse "semver release $D has no kind — write major, minor or patch to $NR/next/kind (to repeat the kind the last release shipped, git rm it in one commit and add it back in the next)"
fi

ALLOW=""; [ "$PRODUCT" != shipyard ] || ALLOW="--allow shipyard"
set --
while IFS= read -r _e; do
  case "$_e" in changes/*|rebuild) set -- "$@" "$NR/next/$_e" ;; esac
done < "$work/entries"
[ ! -f "$nr/notice" ] || set -- "$@" "$NR/notice"
for _e in "$@"; do
  # shellcheck disable=SC2086  # ALLOW is empty or one flag and its word
  (cd "$ROOT" && sh "$SELF/check-release-sentence.sh" $ALLOW "$_e") 2>"$work/sentence" \
    || refuse_always "$(sed -n '1s/^check-release-sentence: //p' "$work/sentence") — release-notes.sh would refuse it; see SKILL.md \"Release notes\""
done

# platform: grep reads [a-z] by collation under cs_CZ on 10.9, so a name check runs it as C (tests/sh-pattern-ranges-test.sh)
if LC_ALL=C grep -qE '^changes/[a-z0-9-]+$' "$work/entries"; then
  echo "check-release-version: ok — $D (committed notes in $NR/next/changes/)"
  exit 0
fi

missing="no release notes for $D — add $NR/next/changes/<slug>"
[ -n "$B" ] || refuse "$missing (a first release)"
owned
[ ! -s "$work/owned" ] || refuse "$missing (own code changed since $B: $(dirs < "$work/owned"))"
_rc=0; sh "$SELF/action-ref-moves.sh" --root "$ROOT" "refs/tags/$B" "$sha" > "$work/actions" 2>"$work/err" || _rc=$?
case "$_rc" in
  0) : ;;
  # spec: tests/check-release-version-test.sh "actionlogic" -- only shipyard ships its .github/ (reusable
  #       workflows and actions, run @v1); elsewhere it is CI, which own-code-pathspecs.sh leaves out of own
  #       code, so "needs a note" stays "needs a release" (release-needed.sh --own-code)
  1) [ "$PRODUCT" != shipyard ] || refuse "$missing ($(sed -n "s/^action-ref-moves: \(.*\): /\1 since $B: /p" "$work/err"))" ;;
  *) sed 's/^/check-release-version: /' "$work/err" >&2; exit 2 ;;
esac
pathspecs pins
changed pins > "$work/pinned"
[ -s "$work/pinned" ] || [ -s "$work/actions" ] || refuse "$missing (no pin moved since $B)"
if [ -n "$NOTES" ]; then
  if ! grep -qE '^### (Build ingredients|Pinned actions)[[:space:]]*$' "$NOTES" && ! grep -q '^- New upstream: ' "$NOTES"; then
    refuse "$missing (the generated notes do not say what moved)"
  fi
  echo "check-release-version: ok — $D (only pins moved since $B, and the generated notes say what moved)"
  exit 0
fi
echo "check-release-version: ok — $D (only pins moved since $B)"
