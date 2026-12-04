#!/bin/sh
# platform: host-agnostic
#   usage: check-release-version.sh --product SHORT --version V --sha SHA --publishing yes|no
#                                   [--mode auto|local] [--root DIR] [--notes-file FILE]
#          Exit 0 passes, 1 refuses, 2 is a usage or checkout error. In order:
#            1. --publishing is yes or no, --mode auto or local, and the checkout at DIR is SHA.
#            2. V is the version release-version.sh derives (D) under MODE, else it says why D differs,
#               and names the --mode to pass when the other mode derives V.
#            3. --publishing no passes here: notes are only required of a publishing run.
#            4. NR/next is gone (NR is release-notes/, or release-notes/SHORT/ when that exists).
#            5. semver: NR/D/kind exists.
#            6. Unless D is a tag on another commit, each NR/D/changes/ file, NR/D/rebuild and NR/notice
#               passes check-release-sentence.sh, as release-notes.sh requires (shipyard may say
#               shipyard).
#            7. NR/D/changes/ commits a file named [a-z0-9-]+, or only pins moved since --previous
#               (no own code, nothing in .github/ but action refs, a pin or an action ref, and FILE,
#               when given, has "### Build ingredients", "### Pinned actions" or "- New upstream: ").
#               The pins are own-code-pathspecs.sh --pins, less any upstream outside port (a
#               counter's line is no upstream bump); a "path:KEY" pin file from ingredient-pins.sh
#               is a pin only when its diff changes literal KEY=VALUE lines alone.
#            8. Prints "check-release-version: ok — D" and why it passed.
#   usage: check-release-version.sh --shipping --product SHORT --sha SHA [--mode auto|local] [--root DIR]
#          Prints yes when something ships changed since --previous (or there is none), else no:
#          top-level *.md, tests/**, release-notes/** and the self-upstream-exclude globs ship nothing.
#          A push that ships nothing does not publish.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Versioning"
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes"
# spec: tests/check-release-version-test.sh
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)"

usage() {
  echo "usage: check-release-version.sh --product SHORT --version V --sha SHA --publishing yes|no [--mode auto|local] [--root DIR] [--notes-file FILE]" >&2
  echo "       check-release-version.sh --shipping --product SHORT --sha SHA [--mode auto|local] [--root DIR]" >&2
  exit 2
}
refuse() { echo "check-release-version: $1" >&2; exit 1; }

ROOT="."; MODE="auto"; PRODUCT=""; V=""; SHA=""; PUBLISHING=""; NOTES=""; SHIPPING=no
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
if [ -n "$NOTES" ] && [ ! -f "$NOTES" ]; then
  echo "check-release-version: --notes-file $NOTES does not exist" >&2
  exit 2
fi
if [ -n "$NOTES" ] && { [ -L "$NOTES" ] || [ ! -s "$NOTES" ]; }; then
  echo "check-release-version: --notes-file $NOTES must be a nonempty regular artifact" >&2
  exit 1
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
  [ -n "$B" ] || { echo yes; exit 0; }
  sh "$SELF/deviations.sh" "$ROOT" > "$work/devs" || exit 2
  set -- . ':(exclude,glob)*.md' ':(exclude,glob)tests/**' ':(exclude,glob)release-notes/**'
  while read -r _check _glob _; do
    if [ "$_check" = self-upstream-exclude ]; then set -- "$@" ":(exclude,glob)$_glob"; fi
  done < "$work/devs"
  shipping_changes=$(git -C "$ROOT" diff --no-ext-diff --no-textconv --no-renames --name-only "refs/tags/$B" "$sha" -- "$@") || {
    echo 'check-release-version: could not inspect shipping changes' >&2
    exit 2
  }
  if [ -n "$shipping_changes" ]; then echo yes; else echo no; fi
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
  git -C "$ROOT" diff --no-ext-diff --no-textconv --no-renames --name-only "refs/tags/$B" "$sha" -- "$@"
}

literal_moves() {   # $1 = a path:KEY pin file; true when its diff between B and SHA changes only literal KEY=VALUE lines
  git -C "$ROOT" diff --no-color --no-ext-diff --no-textconv -U0 "refs/tags/$B" "$sha" -- ":(literal)$1" > "$work/literal" ||
    { echo 'check-release-version: cannot read changed pin assignments' >&2;exit 2; }
  awk '
    /^@@/ { h = 1; next }
    !h || !/^[-+]/ { next }
    {
      l = substr($0, 2); sub(/\r$/, "", l)
      if (l !~ /^[ \t]*(export[ \t]+)?[A-Z][A-Z0-9_]*=/ || l ~ /[$`]/) bad = 1
      v = l; sub(/^[^=]*=/, "", v); if (v !~ /[^= \t]/) bad = 1
    }
    END { exit bad }' "$work/literal"
}

owned() {   # writes $work/owned: the own code changed between B and SHA, less each path:KEY pin file whose literal assignments alone moved
  pathspecs own
  changed own > "$work/owned.all" || { echo 'check-release-version: cannot read own-code changes' >&2;exit 2; }
  (cd "$ROOT" && sh "$SELF/ingredient-pins.sh") > "$work/ipins" || refuse "ingredient-pins.sh failed in $ROOT"
  : > "$work/owned"
  while IFS= read -r _f; do
    if grep -q ":" "$work/ipins" && sed -n 's/:.*//p' "$work/ipins" | grep -qxF -- "$_f" && literal_moves "$_f"; then continue; fi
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

if [ "$PUBLISHING" = no ]; then
  echo "check-release-version: ok — $V (not publishing, so notes are not required)"
  exit 0
fi

nr="$ROOT/release-notes"; [ ! -d "$nr/$PRODUCT" ] || nr="$nr/$PRODUCT"
NR="${nr#"$ROOT"/}"

[ ! -e "$nr/next" ] && [ ! -L "$nr/next" ] || refuse "$NR/next is still there — rename it to $NR/$D"

if [ "$scheme" = semver ];then
  kind=$NR/$D/kind
  [ -f "$ROOT/$kind" ] || refuse "semver release $D has no kind — write major, minor or patch to $kind"
  sh "$SELF/policy/git-read.sh" "$ROOT" ls-tree "$sha" -- "$kind" > "$work/kind-tree" || exit 2
  awk '$1~/^100(644|755)$/ && $2=="blob" {n++} END{exit n!=1 || NR!=1}' "$work/kind-tree" ||
    refuse "semver kind must be committed as a regular file: $kind"
  sh "$SELF/policy/git-read.sh" "$ROOT" show "$sha:$kind" > "$work/committed-kind" || exit 2
  real_root=$(CDPATH='' cd "$ROOT" && pwd -P) || exit 2
  kind_parent=$(CDPATH='' cd "$ROOT/$NR/$D" && pwd -P) || exit 2
  [ "$kind_parent" = "${real_root%/}/$NR/$D" ] && [ ! -L "$ROOT/$kind" ] && cmp -s "$ROOT/$kind" "$work/committed-kind" ||
    refuse "semver kind differs from the commit: $kind"
fi

# spec: tests/check-release-version-test.sh -- committed files and the renderable tree must agree at the publish boundary.
TAB="$(printf '\t')"
sh "$SELF/policy/git-read.sh" "$ROOT" ls-tree "$sha" -- "$NR/$D/changes/" "$NR/$D/rebuild" "$NR/notice" > "$work/tree" || exit 2
notes_paths="$work/note-paths"
awk -F"$TAB" -v changes="$NR/$D/changes/" -v rebuild="$NR/$D/rebuild" -v notice="$NR/notice" '
  {
    split($1, mode, " ")
    slug = (index($2, changes) == 1 ? substr($2, length(changes) + 1) : "")
    if (NF != 2 || mode[1] !~ /^100(644|755)$/ || mode[2] != "blob" ||
        !(slug ~ /^[a-z0-9-]+$/ || $2 == rebuild || $2 == notice)) bad = 1
    else print $2
  }
  END { exit bad }
' "$work/tree" > "$notes_paths" || refuse "use regular release-note files and lower-case change slugs in $NR/$D/changes/"
real_root=$(CDPATH='' cd "$ROOT" && pwd -P) || exit 2
_t="$(git -C "$ROOT" rev-parse -q --verify "refs/tags/$D^{commit}" 2>/dev/null)" || _t=""
ALLOW=""; [ "$PRODUCT" != shipyard ] || ALLOW="--allow shipyard"
while IFS= read -r _e; do
  sh "$SELF/policy/git-read.sh" "$ROOT" show "$sha:$_e" > "$work/committed-note" || exit 2
  note_parent=$(CDPATH='' cd "$ROOT/${_e%/*}" 2>/dev/null && pwd -P) || note_parent=
  [ "$note_parent" = "${real_root%/}/${_e%/*}" ] && [ ! -L "$ROOT/$_e" ] && cmp -s "$ROOT/$_e" "$work/committed-note" ||
    refuse "notes file differs from the commit: $_e"
  if [ -z "$_t" ] || [ "$_t" = "$sha" ]; then
    # shellcheck disable=SC2086  # ALLOW is empty or one flag and its word
    (cd "$ROOT" && sh "$SELF/check-release-sentence.sh" $ALLOW "$_e") 2>"$work/sentence" \
      || refuse "$(sed -n '1s/^check-release-sentence: //p' "$work/sentence") — release-notes.sh would refuse it; see SKILL.md \"Release notes\""
  fi
done < "$notes_paths"
for _e in "$nr/$D/changes"/* "$nr/$D/changes"/.* "$nr/$D/rebuild" "$nr/notice"; do
  case "${_e##*/}" in .|..) continue ;; esac
  if [ -e "$_e" ] || [ -L "$_e" ]; then
    grep -qxF -- "${_e#"$ROOT"/}" "$notes_paths" || refuse "notes file differs from the commit: ${_e#"$ROOT"/}"
  fi
done
if awk -v prefix="$NR/$D/changes/" 'index($0, prefix)==1 {found=1} END{exit !found}' "$notes_paths"; then
  echo "check-release-version: ok — $D (committed notes in $NR/$D/changes/)"
  exit 0
fi

missing="no release notes for $D — add $NR/$D/changes/<slug>"
[ -n "$B" ] || refuse "$missing (a first release)"
owned
[ ! -s "$work/owned" ] || refuse "$missing (own code changed since $B: $(dirs < "$work/owned"))"
_rc=0; sh "$SELF/action-ref-moves.sh" --root "$ROOT" "refs/tags/$B" "$sha" > "$work/actions" 2>"$work/err" || _rc=$?
case "$_rc" in
  0) : ;;
  1) refuse "$missing ($(sed -n "s/^action-ref-moves: \(.*\): /\1 since $B: /p" "$work/err"))" ;;
  *) sed 's/^/check-release-version: /' "$work/err" >&2; exit 2 ;;
esac
pathspecs pins
changed pins > "$work/pinned" || { echo 'check-release-version: cannot read changed pins' >&2;exit 2; }
[ -s "$work/pinned" ] || [ -s "$work/actions" ] || refuse "$missing (no pin moved since $B)"
if [ -n "$NOTES" ]; then
  # spec: tests/check-release-version-test.sh -- no heading can substitute for the actual action moves or a due upstream change.
  upstream=
  if [ "$scheme" = port ]; then
    due_rc=0
    MAVERICKS_ROOT="$ROOT" sh "$SELF/policy/rules/upstream-notes.sh" --due "$D" > "$work/due" 2>"$work/due-error" || due_rc=$?
    case "$due_rc" in
      0) upstream=$(cat "$work/due");;
      3) ;;
      *) cat "$work/due-error" >&2;exit 2;;
    esac
  fi
  awk -F '\t' '{printf "- %s: %s → %s\n", $1, $2, $3}' "$work/actions" > "$work/expected-action-notes"
  if ! LC_ALL=C awk -v actions="$work/expected-action-notes" -v upstream="$upstream" -v baseline="$B" '
    FILENAME==actions {wanted[$0]=1; has_actions=1; next}
    /^### / {section=$0; sub(/[ \t]+$/, "", section); next}
    /^##/ || /^---[ \t]*$/ {section=""; next}
    section=="### Pinned actions" && /^- / {
      if(!($0 in wanted) || seen[$0]++) wrong_action=1
    }
    section=="### Build ingredients" {
      if($0=="Changed since " baseline ":") ingredient_baseline=1
      if($0 ~ /^- [*][*][^*]+[*][*]: / && $0 !~ /: still used, now computed rather than pinned /) ingredient_change=1
    }
    section=="### What changed" && /^- New upstream: / {
      if(upstream=="")wrong_upstream=1
      else if(index($0, " " upstream " (was ") || substr($0, length($0)-length(upstream)-1)==" " upstream ".") upstream_change=1
    }
    section=="### What changed" && /^- First release of / && upstream!="" {
      suffix=" " upstream " for Mavericks."
      if(substr($0, length($0)-length(suffix)+1)==suffix)upstream_change=1
    }
    END {
      for(move in wanted)if(!seen[move])wrong_action=1
      if(wrong_action || wrong_upstream || (upstream!="" && !upstream_change))exit 1
      exit !((ingredient_baseline && ingredient_change) || has_actions || upstream_change)
    }
  ' "$work/expected-action-notes" "$NOTES"; then
    refuse "$missing (the generated notes do not say what moved)"
  fi
  echo "check-release-version: ok — $D (only pins moved since $B, and the generated notes say what moved)"
  exit 0
fi
echo "check-release-version: ok — $D (only pins moved since $B)"
