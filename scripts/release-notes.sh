#!/bin/sh
# platform: host-agnostic
#   usage: release-notes.sh --tag T --version V --product P --out FILE [--line L] [--min-os M]
#                           [--short S] [--standalone ARCHIVE]
#     --tag/--version   the release tag and full version (equal for most repos; golang's differ)
#     --product         the BARE product noun ("OpenSSH", "Go", "Signal Desktop"). This composes the
#                       family's prose register: "OpenSSH 9.9p2 for Mavericks (9.9p2-mavericks.6)".
#     --line            upstream-line prefix for a repo shipping parallel lines (golang: "1.26";
#                       "1.26.*" also accepted -- both are normalized to a glob before use)
#     --min-os          emits the install floor line; omit for a product that is not a 10.9 .pkg
#     --short           this product's short name, in a repo whose release-notes/<short>/ nests its tree
#     --standalone      the standalone archive this release publishes, SHORT-VERSION-macos-ARCH.tar.gz;
#                       its own name, top directory and bin/ and .app entries write the Standalone archive
#                       section, and without it the notes have none
#     Generates ONE product's release notes: the Sparkle appcast <description> and the GitHub
#     Release body, which are the same bytes by construction. Sections, in order: title, committed
#     prose (verbatim, never rewritten), Before you update (only with requires/ or rebuild), What
#     changed, Our patches (only when one changed), Build ingredients (only when a pin moved),
#     Pinned actions (only when an action's ref moved), Standalone archive (only with --standalone),
#     footer.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes" --
#       NOTES ARE PART OF THE RELEASE CONTRACT: every gap here is fatal and names its cause. The old
#       doctrine -- prose must never fail a release -- meant every section was appended with
#       `|| true` and 2>/dev/null, so a broken hook or an unfindable baseline produced a shorter body
#       and a green run: openssh never listed an ingredient in any release, and signal-desktop
#       shipped a new upstream with no link.
# spec: tests/release-notes-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib.sh"          # MAVERICKS_ROOT

TAG=""; VER=""; PRODUCT=""; OUT=""; LINE=""; MINOS=""; SHORT=""; SHORT_SET=no; STANDALONE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="$2"; shift 2;;
    --version) VER="$2"; shift 2;;
    --product) PRODUCT="$2"; shift 2;;
    --out) OUT="$2"; shift 2;;
    --line) LINE="$2"; shift 2;;
    --min-os) MINOS="$2"; shift 2;;
    --short) SHORT="$2"; SHORT_SET=yes; shift 2;;
    --standalone) STANDALONE="$2"; shift 2;;
    *) echo "release-notes: unknown argument: $1" >&2; exit 2;;
  esac
done
# spec: tests/release-notes-test.sh "dir-bad-sentence" -- next/'s entries are read into $tmp.d, and a
#       complaint names the file in the repo, never the copy.
shown() { if [ -n "${tmp:-}" ]; then sed "s|$tmp.d/|$MAVERICKS_ROOT/|g"; else cat; fi; }
die() { echo "release-notes: $1" | shown >&2; exit 1; }
[ -n "$TAG" ] || die "--tag is required"
[ -n "$VER" ] || die "--version is required"
[ -n "$PRODUCT" ] || die "--product is required (the bare product noun, e.g. OpenSSH)"
[ -n "$OUT" ] || die "--out is required"

# spec: SKILL.md "Standalone archive" -- the section is read from the archive itself, so a product
#       never writes it by hand and a release without an archive never claims one.
STANDALONE_TEXT=""
if [ -n "$STANDALONE" ]; then
  sa_name="${STANDALONE##*/}"
  sa_short="${sa_name%-"$VER"-macos-*.tar.gz}"
  case "$sa_name" in
    "$sa_short-$VER-macos-universal.tar.gz"|"$sa_short-$VER-macos-x86_64.tar.gz"|"$sa_short-$VER-macos-arm64.tar.gz") ;;
    *) die "--standalone $STANDALONE is not named SHORT-$VER-macos-ARCH.tar.gz (ARCH universal, x86_64 or arm64), so it is not this release's standalone archive" ;;
  esac
  case "$sa_short" in
    # platform: bash 3.2 (/bin/sh on 10.9 and on macOS) matches a range in a shell pattern by the locale's
    #           collation: under en_US.UTF-8, a-z holds A to Y and A-Z holds b to z, so one case is spelled out (QUEUE 408)
    ''|-*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) die "--standalone $STANDALONE does not begin with a short name" ;;
  esac
  if [ "$SHORT_SET" = yes ] && [ "$sa_short" != "$SHORT" ]; then die "--standalone $STANDALONE is $sa_short's archive, not --short $SHORT's"; fi
  [ -f "$STANDALONE" ] && [ -r "$STANDALONE" ] || die "--standalone $STANDALONE cannot be read"
  sa_top="$sa_short-$VER"
  sa_list="$(tar -tzf "$STANDALONE" 2>/dev/null)" || die "--standalone $STANDALONE cannot be listed as a gzipped tar"
  sa_bin="$(printf '%s\n' "$sa_list" | LC_ALL=C awk -v p="$sa_top/bin/" '
    { sub(/^\.\//, "") }
    index($0, p) == 1 { r = substr($0, length(p) + 1); if (r != "" && r !~ /\//) print r }' | LC_ALL=C sort -u)"
  sa_apps="$(printf '%s\n' "$sa_list" | LC_ALL=C awk -v p="$sa_top/" '
    { sub(/^\.\//, "") }
    index($0, p) == 1 { r = substr($0, length(p) + 1); sub(/\/.*/, "", r); if (r ~ /\.app$/) print r }' | LC_ALL=C sort -u)"
  printf '%s\n' "$sa_list" | LC_ALL=C awk -v t="$sa_top" '{ sub(/^\.\//, ""); sub(/\/$/, "") } $0 == t || index($0, t "/") == 1 { f = 1 } END { exit !f }' \
    || die "--standalone $STANDALONE has no top directory $sa_top/"
  STANDALONE_TEXT="$(printf '### Standalone archive\n- `%s` unpacks anywhere and runs from there, with no installer and no root.\n' "$sa_name")"
  sa_run="$(printf '%s\n' "$sa_bin" | awk -v t="$sa_top" '
    NF { c[++n] = "`" $0 "`" }
    END {
      if (n == 1) { printf "- Run `%s/bin/%s`.\n", t, substr(c[1], 2, length(c[1]) - 2); exit }
      if (n == 0) exit
      m = (n > 5) ? 5 : n; s = c[1]
      for (i = 2; i <= m; i++) s = s ((i == m && n <= 5) ? " and " : ", ") c[i]
      if (n > 5) s = s " and " (n - 5) " more"
      printf "- Its commands are in `%s/bin/`: %s.\n", t, s
    }')"
  sa_open="$(printf '%s\n' "$sa_apps" | awk -v t="$sa_top" 'NF { printf "- Open `%s/%s`.\n", t, $0 }')"
  [ -z "$sa_run" ] || STANDALONE_TEXT="$STANDALONE_TEXT
$sa_run"
  [ -z "$sa_open" ] || STANDALONE_TEXT="$STANDALONE_TEXT
$sa_open"
  STANDALONE_TEXT="$STANDALONE_TEXT
- It has no updater: install the pkg, or download a newer archive, to update."
fi

if [ -n "$LINE" ]; then
  case "$LINE" in
    *'*') ;;                      # already a glob
    *) LINE="$LINE.*" ;;
  esac
fi

registered() {
  rc=0; sh "$SELF/product-name.sh" repo "$1" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] && REGISTRY_BROKEN=yes || REGISTRY_BROKEN=no
  [ "$rc" -eq 0 ]
}
registry_complaint() {
  if [ "$REGISTRY_BROKEN" = yes ]; then echo "$1: the product registry could not be read (scripts/product-name.sh)"
  else echo "$1 is not a registered product short name (scripts/product-name.sh)"; fi
}
if [ "$SHORT_SET" = yes ]; then
  case "$SHORT" in
    ''|-*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) die "--short '$SHORT' is not a short name ([a-z0-9][a-z0-9-]*)" ;;
  esac
  registered "$SHORT" || die "$(registry_complaint "--short '$SHORT'")"
fi

cd "$MAVERICKS_ROOT"

[ "$(git rev-parse --is-shallow-repository 2>/dev/null)" = false ] \
  || die "$MAVERICKS_ROOT is a shallow clone, so release tags are unknown and the release kind cannot be decided (use fetch-depth: 0)"
git tag --list >/dev/null 2>&1 || die "cannot list release tags in $MAVERICKS_ROOT"

UP="${VER%%-mavericks.*}"
SELF_UPSTREAM=no
if [ "$UP" = "$VER" ]; then SELF_UPSTREAM=yes; fi

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes"
#       -- --tag-glob 'v*.*.*' (never 'v[0-9]*') excludes the moving major tag (v1, no dot) before
#       it is ever compared. tests/release-notes-test.sh's "selfvglob" case is a mutation test for
#       this branch: deleting it left the suite green.
SELF_GLOB=""
if [ "$SELF_UPSTREAM" = yes ]; then
  case "$TAG" in
    v[0-9]*) SELF_GLOB='v*.*.*' ;;
    [0-9]*)  SELF_GLOB='[0-9]*' ;;
  esac
fi

# platform: `git clone --no-tags` (or actions/checkout fetch-tags: false) leaves `git tag --list`
#           succeeding with empty output, so the shallow guard above never fires for it.
# spec: tests/release-notes-test.sh "notags" -- a second, independent check for exactly that gap.
if [ "$SELF_UPSTREAM" = no ]; then
  UPTAGS="$(git tag --list "$UP-mavericks.*" 2>/dev/null || true)"
  if [ -z "$UPTAGS" ]; then
    N="${VER##*-mavericks.}"
    case "$N" in
      1) ;;
      *) die "$VER is -mavericks.$N but no $UP-mavericks.* tags are visible in $MAVERICKS_ROOT, so it is unknown whether this is a first release or a repackage (tags may not be fetched -- use fetch-tags: true or fetch-depth: 0)" ;;
    esac
  fi
fi

# spec: tests/release-notes-test.sh "prevtagfails" -- an EMPTY result is legitimate (a genuine first
#       release has no baseline); a NON-ZERO exit from previous-release-tag.sh itself is not, and
#       must not be swallowed into the same "no baseline" reading.
if [ -n "$SELF_GLOB" ]; then
  PREV="$(sh "$SELF/previous-release-tag.sh" --tag-glob "$SELF_GLOB" "$TAG")" && prevrc=0 || prevrc=$?
else
  PREV="$(sh "$SELF/previous-release-tag.sh" "$TAG" ${LINE:+"$LINE"})" && prevrc=0 || prevrc=$?
fi
[ "$prevrc" -eq 0 ] \
  || die "previous-release-tag.sh failed (exit $prevrc) for $TAG; cannot decide the compare baseline or whether an ingredient moved without it"

# spec: tests/release-notes-test.sh "linefatal" -- an unmatched --line is indistinguishable from "no
#       earlier release" here, so a repackage would otherwise publish with no ingredient section and
#       no compare link, green. N=1 is left alone: a first release of a new line has no baseline.
if [ -n "$LINE" ] && [ -z "$PREV" ] && [ "$SELF_UPSTREAM" = no ]; then
  case "${VER##*-mavericks.}" in
    1) ;;
    *) die "--line matches no ${LINE}-mavericks.* tag, so $VER (a repackage) would ship with no compare link and no ingredient section; pass the prefix the tags actually carry (1.26, not 126)" ;;
  esac
fi

tmp="$(mktemp "${TMPDIR:-/tmp}/release-notes.XXXXXX")"
footer_tmp="$(mktemp "${TMPDIR:-/tmp}/release-notes-footer.XXXXXX")"
trap 'rm -rf "$tmp" "$footer_tmp" "$tmp.err" "$tmp.pins" "$tmp.notpins" "$tmp.d" "$tmp.sent"' EXIT

if [ "$SELF_UPSTREAM" = yes ]; then
  printf '## %s %s\n' "$PRODUCT" "$VER" > "$tmp"
else
  printf '## %s %s for Mavericks (%s)\n' "$PRODUCT" "$UP" "$VER" > "$tmp"
fi

# spec: SKILL.md "Release notes" -- a tag that names a commit other than HEAD is already minted; its
#       committed prose publishes as is.
minted() {
  _t="$(git -C "$MAVERICKS_ROOT" rev-parse -q --verify "refs/tags/$TAG^{commit}")" || return 1
  [ "$_t" != "$(git -C "$MAVERICKS_ROOT" rev-parse HEAD)" ]
}

# spec: SKILL.md "Release notes" -- committed .md prose publishes only for a minted tag; a new
#       release writes release-notes/<TAG>/ instead (both under release-notes/<short>/ when --short
#       names a nested tree). Any mark line is stripped, never shown to readers.
readable_dir() {
  { [ -r "$1" ] && [ -x "$1" ]; } || die "$1 cannot be read; fix its permissions"
}
ROOT="$MAVERICKS_ROOT/release-notes"
if [ -d "$ROOT" ]; then
  readable_dir "$ROOT"
  if [ -n "$SHORT" ] && [ -d "$ROOT/$SHORT" ]; then ROOT="$ROOT/$SHORT"; readable_dir "$ROOT"; fi
fi
DIR="$ROOT/$TAG"
MARK='<!-- edited by a human -->'
notes="$ROOT/${TAG}.md"
if [ -f "$notes" ] && [ -s "$notes" ]; then
  minted || die "$notes is prose for a release not yet published. Write $DIR/changes/<slug> files instead; see SKILL.md \"Release notes\"."
  awk -v m="$MARK" '{ l = $0; sub(/\r$/, "", l); sub(/[ \t]+$/, "", l); if (l != m) print }' "$notes" > "$tmp.prose" \
    || die "could not read $notes"
  if [ -s "$tmp.prose" ]; then
    printf '\n' >> "$tmp"; cat "$tmp.prose" >> "$tmp"
  fi
  rm -f "$tmp.prose"
fi

# spec: SKILL.md "Release notes" -- release-notes/<TAG>/ holds changes/<slug>, rebuild and
#       requires/<short>, and release-notes/notice a standing footer line; a repo tagging products
#       separately nests them under release-notes/<short>/. Anything else there fails, naming it.
#       A minted tag skips only the sentence check, so a later rule never reddens its regeneration.
MINTED=no; if minted; then MINTED=yes; fi
# spec: SKILL.md "Release notes" -- a directory named for any other tag would be silently dropped, so
#       a new release refuses one that is not an existing tag or a product's nest. A minted tag's
#       regeneration leaves alone notes staged for the release after it.
if [ "$MINTED" = no ]; then
  for e in "$ROOT"/*; do
    [ -d "$e" ] || continue
    b="${e##*/}"
    [ "$b" = "$TAG" ] && continue
    [ "$b" = "$SHORT" ] && continue
    [ "$b" = next ] && continue
    git rev-parse -q --verify "refs/tags/$b^{commit}" >/dev/null && continue
    sh "$SELF/product-name.sh" repo "$b" >/dev/null 2>&1 && continue
    die "$e is release notes for $b, which is not an existing tag; move its entries into $ROOT/next/ (see SKILL.md \"Release notes\")"
  done
fi
# spec: SKILL.md "Release notes" -- a release's notes are the entries under next/ added since the
#       previous release tag, so no branch names the version it will ship as; a minted tag reads them
#       at its own commit. A release-notes/<TAG>/ is history: only a minted tag may have one.
if [ -d "$DIR" ]; then
  [ "$MINTED" = yes ] || die "$DIR names $TAG, which is not released yet; move its entries into $ROOT/next/ (git mv $DIR/* $ROOT/next/), where the release that ships them picks them up (see SKILL.md \"Release notes\")"
else
  REV=HEAD; [ "$MINTED" = no ] || REV="$TAG"
  NREL="${ROOT#"$MAVERICKS_ROOT"/}"
  # spec: tests/release-notes-test.sh "dir-twice" -- the entries' base is the release tag nearest
  #       before REV in history: previous-release-tag.sh gives the newest other tag, which for a
  #       minted tag's regeneration is a LATER release.
  from="$REV"
  if [ "$(git -C "$MAVERICKS_ROOT" rev-parse -q --verify "refs/tags/$TAG^{commit}" 2>/dev/null)" = "$(git -C "$MAVERICKS_ROOT" rev-parse "$REV^{commit}")" ]; then
    from="$REV^"
  fi
  EBASE=""
  if git -C "$MAVERICKS_ROOT" rev-parse -q --verify "$from^{commit}" >/dev/null; then
    EBASE="$(git -C "$MAVERICKS_ROOT" describe --tags --abbrev=0 --match "${SELF_GLOB:-${LINE:-*}-mavericks.*}" "$from" 2>/dev/null)" || EBASE=""
  fi
  ents="$(sh "$SELF/release-notes-entries.sh" --root "$MAVERICKS_ROOT" --notes "$NREL" --base "$EBASE" --rev "$REV")" \
    || die "cannot tell which of $ROOT/next/'s entries this release ships (see the complaint above)"
  if [ -n "$ents" ]; then
    DIR="$tmp.d/$NREL/next"
    while IFS= read -r e; do
      mkdir -p "$(dirname "$DIR/$e")"
      git -C "$MAVERICKS_ROOT" show "$REV:$NREL/next/$e" > "$DIR/$e" || die "cannot read $NREL/next/$e at $REV"
    done <<EOF
$ents
EOF
  fi
fi
ALLOW=""; if [ "$PRODUCT" = Shipyard ]; then ALLOW="--allow shipyard"; fi
line1() {
  awk 'NR == 1 { gsub(/\r/, ""); sub(/^[[:space:]]+/, ""); sub(/[[:space:]]+$/, ""); print; exit }' "$1" \
    || die "could not read $1"
}
sentence() {
  { [ -f "$1" ] && [ -r "$1" ]; } || die "cannot read $1"
  [ "$MINTED" = yes ] && return 0
  # shellcheck disable=SC2086  # ALLOW is empty or one flag and its word
  sh "$SELF/check-release-sentence.sh" $ALLOW "$1" 2>"$tmp.sent" \
    || { shown < "$tmp.sent" >&2; die "$1 is not one release-note sentence (see the complaint above); see SKILL.md \"Release notes\""; }
}
if [ -d "$DIR" ]; then
  readable_dir "$DIR"
  for e in "$DIR"/* "$DIR"/.*; do
    case "${e##*/}" in .|..) continue ;; esac
    { [ -e "$e" ] || [ -L "$e" ]; } || continue
    case "${e##*/}" in
      changes|requires) { [ -d "$e" ] && [ ! -L "$e" ]; } || die "$e must be a directory" ;;
      rebuild) sentence "$e" ;;
      kind)
        { [ -f "$e" ] && [ -r "$e" ]; } || die "cannot read $e"
        [ "$(awk 'NR == 1 { l = $0; gsub(/\r/, "", l); sub(/^[[:space:]]+/, "", l); sub(/[[:space:]]+$/, "", l); if (l == "major" || l == "minor" || l == "patch") ok = 1; next } /[^[:space:]]/ { bad = 1 } END { print (ok && !bad) ? "ok" : "no" }' "$e")" = ok ] \
          || die "$e: holds one word, major, minor or patch" ;;
      *) die "$e is not a release-notes entry (only changes/, kind, rebuild and requires/ are); see SKILL.md \"Release notes\"" ;;
    esac
  done
  for sub in changes requires; do
    [ -d "$DIR/$sub" ] || continue
    readable_dir "$DIR/$sub"
    n=0
    for e in "$DIR/$sub"/* "$DIR/$sub"/.*; do
      b="${e##*/}"
      case "$b" in .|..) continue ;; esac
      { [ -e "$e" ] || [ -L "$e" ]; } || continue
      n=$((n + 1))
      [ -f "$e" ] || die "$e must be a file"
      if [ "$sub" = changes ]; then
        case "$b" in *[!abcdefghijklmnopqrstuvwxyz0-9-]*) die "$e: a change's name is [a-z0-9-]+ (the names order the bullets)" ;; esac
        sentence "$e"
      else
        registered "$b" || die "$(registry_complaint "$e: $b")"
        [ -r "$e" ] || die "$e cannot be read; fix its permissions"
        [ "$(awk '/[^[:space:]]/ { n++ } END { print n + 0 }' "$e")" -le 1 ] \
          || die "$e: holds one line, the minimum version"
        v="$(line1 "$e")"
        case "$v" in
          [0-9]*[!0-9A-Za-z.+-]*|[!0-9]*|'') die "$e: line 1 must be a minimum version ([0-9][0-9A-Za-z.+-]*), not '$v'" ;;
        esac
      fi
    done
    [ "$n" -gt 0 ] || die "$DIR/$sub is empty; remove it or add an entry"
  done
  if [ -d "$DIR/requires" ] || [ -f "$DIR/rebuild" ]; then
    printf '\n### Before you update\n' >> "$tmp"
    if [ -d "$DIR/requires" ]; then
      for b in $(LC_ALL=C ls "$DIR/requires"); do
        v="$(line1 "$DIR/requires/$b")"
        printf -- '- Install %s %s or later first.\n' "$b" "$v" >> "$tmp"
      done
    fi
    if [ -f "$DIR/rebuild" ]; then
      v="$(line1 "$DIR/rebuild")"
      printf -- '- %s\n' "$v" >> "$tmp"
    fi
  fi
fi
NOTICE=""
if [ -e "$ROOT/notice" ] || [ -L "$ROOT/notice" ]; then
  sentence "$ROOT/notice"
  NOTICE="$(line1 "$ROOT/notice")"
fi
HAS_CHANGES=""; if [ -d "$DIR/changes" ]; then HAS_CHANGES=yes; fi

printf '\n### What changed\n' >> "$tmp"
if [ -n "$HAS_CHANGES" ]; then
  for b in $(LC_ALL=C ls "$DIR/changes"); do
    v="$(line1 "$DIR/changes/$b")"
    printf -- '- %s\n' "$v" >> "$tmp"
  done
fi

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Consuming a
#       Mavergreen toolchain + auto-propagation" -- "Name that caller
#       .github/workflows/repackage-on-ingredient-bump.yml": the conventional path wins outright: a
#       repo naming the caller something else falls through to DISCOVERY (naming the reusable
#       workflow on a non-comment line -- not a `uses:.*<filename>` regex, which a folded `uses: >-`
#       scalar defeats), and discovery finding more than one candidate stops the release rather than
#       guessing. tests/release-notes-test.sh's badcaller/nopins/unwired/decoytrap/foldedcaller/
#       commentonly/twocallers cases are this rule's regression suite.
CALLER=""
default_caller="$MAVERICKS_ROOT/.github/workflows/repackage-on-ingredient-bump.yml"
is_caller() {
  grep -v '^[[:space:]]*#' "$1" 2>/dev/null | grep -Fq 'repackage-on-ingredient-bump.yml'
}
# spec: scripts/ingredient-pins.sh -- it also reads the Declared state,
#       so a repo whose caller has retired still names its pins, and its notes never call a real bump
#       packaging-only
DECLARED="$(cd "$MAVERICKS_ROOT" && sh "$SELF/declared-state.sh" .)" \
  || die "declared-state.sh cannot read INGREDIENTS.md's Declared state (see the complaint above)"
if [ -f "$default_caller" ] && is_caller "$default_caller"; then
  CALLER="$default_caller"
else
  ncand=0; candidates=""
  for f in "$MAVERICKS_ROOT"/.github/workflows/*.yml "$MAVERICKS_ROOT"/.github/workflows/*.yaml; do
    [ -f "$f" ] || continue
    is_caller "$f" || continue
    ncand=$((ncand + 1)); CALLER="$f"
    candidates="${candidates:+$candidates, }$f"
  done
  [ "$ncand" -le 1 ] \
    || die "more than one workflow names repackage-on-ingredient-bump.yml and none of them is at the conventional path .github/workflows/repackage-on-ingredient-bump.yml, so which one defines this repo's ingredient pins is ambiguous: $candidates (rename the real caller to the conventional path, or drop the mention from the other)"
fi
PINS=""
if [ -n "$DECLARED" ]; then
  PINS="$(cd "$MAVERICKS_ROOT" && sh "$SELF/ingredient-pins.sh" ${CALLER:+"$CALLER"})" \
    || die "ingredient-pins.sh failed reading the Declared state's pins"
elif [ -n "$CALLER" ]; then
  PINS="$(sh "$SELF/ingredient-pins.sh" "$CALLER")" \
    || die "ingredient-pins.sh failed reading the pins $CALLER watches; a repackage caller whose pins cannot be read must not ship notes that call it packaging-only"
  [ -n "$PINS" ] || die "$CALLER calls repackage-on-ingredient-bump.yml but ingredient-pins.sh found no pins in it (check its 'paths:' list and own-upstream-paths)"
fi
# spec: tests/release-checks-agree-test.sh -- every pin version-check counts (own-code-pathspecs.sh
#       --pins) reaches Build ingredients, with a repackage caller or without one; an upstream is not
#       an ingredient: UPSTREAM_VERSION, each declared upstream file, Declared state's upstream and
#       the caller's own-upstream-paths.
sh "$SELF/own-code-pathspecs.sh" --root . --pins > "$tmp.pins" \
  || die "own-code-pathspecs.sh cannot list this repo's pins (see the complaint above)"
{
  echo UPSTREAM_VERSION
  sh "$SELF/versioning.sh" --root . | cut -f3
  sh "$SELF/declared-state.sh" . | awk -F'\t' '$1 == "upstream" { sub(/:.*/, "", $2); print $2 }'
  [ -z "$CALLER" ] || sh "$SELF/ingredient-pins.sh" --own-upstream "$CALLER" | sed 's/:.*//'
  printf '%s\n' "$PINS" | sed 's/:.*//'
} | sed '/^$/d' > "$tmp.notpins" || die "cannot read which pins are upstreams (see the complaint above)"
set --
while IFS= read -r _s; do set -- "$@" "$_s"; done < "$tmp.pins"
EXTRA="$(git ls-files -- "$@" | LC_ALL=C sort -u | grep -vxF -f "$tmp.notpins" || :)"
[ -z "$EXTRA" ] || PINS="$(printf '%s\n%s\n' "$PINS" "$EXTRA" | sed '/^$/d')"
rm -f "$tmp.pins" "$tmp.notpins"
# spec: tests/release-notes-test.sh "r3new"/"r1d" -- this repo's owner/repo names its own compare
#       view; with neither source, a link is left out rather than guessed.
SLUG="${GITHUB_REPOSITORY:-}"
if [ -z "$SLUG" ]; then
  short="$(printf '%s' "$PRODUCT" | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ ' 'abcdefghijklmnopqrstuvwxyz-')"
  if own="$(sh "$SELF/product-name.sh" repo "$short" 2>/dev/null)"; then SLUG="Mavergreen/$own"; fi
fi

INGREDIENTS=""
if [ -n "$PREV" ] && [ -n "$PINS" ]; then
  # shellcheck disable=SC2086  # PINS is a deliberate list of paths
  INGREDIENTS="$(sh "$SELF/ingredient-notes.sh" ${SLUG:+--repo "$SLUG" --tag "$TAG"} "$PREV" $PINS)" \
    || die "cannot read the ingredient pins that moved since $PREV; a repackage that cannot say what moved must not ship"
fi

# spec: SKILL.md "Release notes" -- an action's ref is a pin, so a release where only refs moved says which.
ACTIONS=""
if [ -n "$PREV" ]; then
  ACTIONS="$(sh "$SELF/action-ref-moves.sh" --root "$MAVERICKS_ROOT" "$PREV" HEAD 2>"$tmp.err")" && arc=0 || arc=$?
  [ "$arc" -le 1 ] || { cat "$tmp.err" >&2; die "cannot read which actions' refs moved since $PREV (see the complaint above)"; }
  [ -z "$ACTIONS" ] || ACTIONS="$(printf '### Pinned actions\n%s\n' "$ACTIONS" | awk -F'\t' 'NR == 1 { print; next } { printf "- %s: %s → %s\n", $1, $2, $3 }')"
fi

# spec: tests/release-notes-test.sh "patchadd" -- tailscale 1.102.4-mavericks.7 added
#       patches/darwin-exit-nodes.patch (exit nodes on macOS) and its notes still said "packaging
#       changes only": a change to OUR modifications of the upstream source is a behaviour change a
#       reader is owed. Pins are excluded because ingredient-notes.sh already reports them. A
#       self-upstream product has no upstream to modify, so nothing here applies to it.
PATCHES=""
if [ -n "$PREV" ] && [ "$SELF_UPSTREAM" = no ]; then
  # shellcheck disable=SC2086  # PINS is a deliberate list of paths
  PATCHES="$(sh "$SELF/patch-notes.sh" "$PREV" $PINS)" \
    || die "cannot read which of our patches changed since $PREV; a release that cannot say whether it changed our patches must not ship"
fi

# spec: tests/release-notes-test.sh "r3*" -- a self-upstream release says why it was cut, as a
#       port's does: an ingredient-only YYYYMMDD.N repackage that read "Release of <product>" looked
#       like new code. The compare names the tags, since shipyard's v1.0.209 is version 1.0.209.
if [ "$SELF_UPSTREAM" = yes ]; then
  date_of() {
    case "$1" in
      [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].*[0-9]) printf '%s' "${1%%.*}" ;;
    esac
  }
  if [ -z "$PREV" ] && [ -z "$(git tag --list)" ]; then
    # spec: tests/release-notes-test.sh "m4" -- "First release" is a claim; a checkout that only
    #       lacks its tags must not make it. N > 1 on a date says earlier releases exist, and in CI
    #       the repo's own releases say so for any scheme.
    unfetched="cannot see this repo's earlier release tags, so \"First release\" may be false (fetch tags: fetch-depth: 0)"
    case "$VER" in
      [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].1) ;;
      [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].*[0-9]) die "$VER is not its date's first release, but this $unfetched" ;;
    esac
    if [ "${GITHUB_ACTIONS:-}" = true ] && [ -n "$SLUG" ]; then
      # spec: tests/release-notes-test.sh "m4" -- a gh that cannot list (no GH_TOKEN on the step)
      #       proves nothing either way, so it warns and trusts the checkout.
      if released="$(gh release list --repo "$SLUG" --limit 1 --json tagName --jq '.[0].tagName // empty' 2>/dev/null)"; then
        [ -z "$released" ] || die "$SLUG has released $released, but this $unfetched"
      else
        echo "release-notes: warning: gh cannot list $SLUG's releases (is GH_TOKEN set on this step?), so a first release is taken on the checkout's word" >&2
      fi
    fi
  fi
  if [ -z "$PREV" ]; then
    printf -- '- First release of %s %s.\n' "$PRODUCT" "$VER" >> "$tmp"
  elif [ -n "$(date_of "$VER")" ] && [ "$(date_of "$VER")" = "$(date_of "$PREV")" ] \
       && { [ -n "$INGREDIENTS" ] || [ -z "$HAS_CHANGES" ]; }; then
    if [ -n "$INGREDIENTS" ]; then
      if [ -n "$HAS_CHANGES" ]; then
        printf -- '- Rebuilt because build ingredients moved (below).\n' >> "$tmp"
      else
        printf -- '- Rebuilt because build ingredients moved (below); no change to %s itself.\n' "$PRODUCT" >> "$tmp"
      fi
    else
      printf -- '- Repackage of %s %s; packaging changes only.\n' "$PRODUCT" "$(date_of "$VER")" >> "$tmp"
    fi
  else
    prevver="$PREV"
    [ "$TAG" != "v$VER" ] || prevver="${PREV#v}"
    printf -- '- New release of %s %s (was %s).\n' "$PRODUCT" "$VER" "$prevver" >> "$tmp"
    [ -z "$SLUG" ] \
      || printf -- '  [Changes since %s](https://github.com/%s/compare/%s...%s)\n' "$PREV" "$SLUG" "$PREV" "$TAG" >> "$tmp"
  fi
else
  set +e
  URL="$(sh "$SELF/upstream-notes.sh" --url-only "$VER")"; urc=$?
  set -e
  case "$urc" in
    0)
      if [ -n "$PREV" ]; then
        printf -- '- New upstream: %s %s (was %s).\n' "$PRODUCT" "$UP" "${PREV%%-mavericks.*}" >> "$tmp"
      else
        printf -- '- First release of %s %s for Mavericks.\n' "$PRODUCT" "$UP" >> "$tmp"
      fi
      printf -- '  [Upstream release notes for %s](%s)\n' "$UP" "$URL" >> "$tmp"
      ;;
    3)  # a repackage: no upstream change
      if [ -n "$INGREDIENTS" ] && [ -n "$PATCHES" ]; then
        printf -- '- Repackage of upstream %s %s, rebuilt because build ingredients moved and our patches changed (below).\n  No upstream change.\n' \
          "$PRODUCT" "$UP" >> "$tmp"
      elif [ -n "$INGREDIENTS" ]; then
        printf -- '- Repackage of upstream %s %s, rebuilt because build ingredients moved (below).\n  No upstream change.\n' \
          "$PRODUCT" "$UP" >> "$tmp"
      elif [ -n "$PATCHES" ]; then
        printf -- '- Repackage of upstream %s %s with changes to our patches (below).\n  No upstream change.\n' \
          "$PRODUCT" "$UP" >> "$tmp"
      elif [ -n "$HAS_CHANGES" ]; then
        printf -- '- Built on upstream %s %s (no upstream change).\n' "$PRODUCT" "$UP" >> "$tmp"
      else
        printf -- '- Repackage of upstream %s %s; packaging changes only.\n' "$PRODUCT" "$UP" >> "$tmp"
      fi
      ;;
    4)  # no hook -- allowed ONLY where the repo declares why
      grep -q 'No upstream release notes: *[^ ]' "$MAVERICKS_ROOT/INGREDIENTS.md" 2>/dev/null \
        || die "$VER ships a new upstream but this repo has no build/upstream-release-notes-url.sh, and INGREDIENTS.md does not say why (add the hook, or a line 'No upstream release notes: <reason>')"
      printf -- '- New upstream: %s %s.\n' "$PRODUCT" "$UP" >> "$tmp"
      ;;
    *)  # a hook that failed, or printed something that is not one URL
      die "$VER ships a new upstream but upstream-release-notes-url.sh did not print exactly one URL for $UP (run it by hand to see why)"
      ;;
  esac
fi

[ -z "$PATCHES" ] || printf '\n%s\n' "$PATCHES" >> "$tmp"
[ -z "$INGREDIENTS" ] || printf '\n%s\n' "$INGREDIENTS" >> "$tmp"
[ -z "$ACTIONS" ] || printf '\n%s\n' "$ACTIONS" >> "$tmp"
[ -z "$STANDALONE_TEXT" ] || printf '\n%s\n' "$STANDALONE_TEXT" >> "$tmp"

# spec: tests/release-notes-test.sh "nofooter"/"withfooter" -- the footer's '---' rule is buffered
#       separately and emitted only when at least one footer line follows it; swift-toolchain has
#       neither a --min-os floor nor (in a fixture with no remote) a compare link.
[ -z "$NOTICE" ] || printf '%s\n' "$NOTICE" >> "$footer_tmp"
if [ -n "$MINOS" ]; then
  if [ -s "$footer_tmp" ]; then printf '\n' >> "$footer_tmp"; fi
  printf 'Requires Mac OS X %s or later.\n' "$MINOS" >> "$footer_tmp"
fi

if [ -n "$PREV" ]; then
  if [ -n "${GITHUB_SERVER_URL:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; then
    REPO_URL="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"
  else
    origin="$(git config --get remote.origin.url 2>/dev/null || true)"
    case "$origin" in
      git@github.com:*) REPO_URL="https://github.com/$(printf '%s' "${origin#git@github.com:}" | sed 's/\.git$//')" ;;
      https://github.com/*) REPO_URL="$(printf '%s' "$origin" | sed 's/\.git$//')" ;;
      *) REPO_URL="" ;;
    esac
  fi
  if [ -n "$REPO_URL" ]; then
    # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release
    #       notes" -- "Every footer line gets a blank line BEFORE it, never after the line it
    #       follows": the rule binds anything appended after this generator hands the file off too
    #       (the release-doctrine session's `Mavergreen-State:` marker is the live case), which
    #       is why it is written down here even though this file cannot enforce that append itself.
    # platform: `[ -s "$f" ] && cmd`, as the LAST command of a script or function, returns non-zero
    #           under `set -e` and aborts the caller when the test is false.
    if [ -s "$footer_tmp" ]; then
      printf '\n' >> "$footer_tmp"
    fi
    printf '[All changes since %s](%s/compare/%s...%s)\n' "$PREV" "$REPO_URL" "$PREV" "$TAG" >> "$footer_tmp"
  fi
fi

if [ -s "$footer_tmp" ]; then
  printf '\n---\n' >> "$tmp"
  cat "$footer_tmp" >> "$tmp"
fi

if ! shape="$(sh "$SELF/check-release-notes.sh" "$tmp" "$VER" 2>&1 >/dev/null)"; then
  printf '%s\n' "$shape" >&2
  # spec: tests/release-notes-test.sh "bare" -- a moved pin with no link source is the repo's to fix.
  case "$shape" in
    *'unlinked:'*) die "a moved build ingredient says nothing about where its change is described (see the complaint above); the fix is in this repo: a Renovate manager, a REPO=, or an unlinked: declaration" ;;
  esac
  if [ -f "$notes" ] && [ -s "$notes" ]; then
    die "the generated body failed the family shape check (see the complaint above); likely cause: the committed prose at $notes"
  else
    die "the generated body failed the family shape check (see the complaint above); this is a bug in release-notes.sh"
  fi
fi

mkdir -p "$(dirname "$OUT")"
cat "$tmp" > "$OUT"
echo "release-notes: wrote $OUT for $VER"
