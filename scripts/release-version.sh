#!/bin/sh
# platform: host-agnostic
#   usage: release-version.sh --product SHORT [--root DIR] [--ref REV] [--mode auto|local] [--previous] [--no-derive] [--metadata-out NEW_FILE]
#          Prints the release tag the product's declared versioning scheme gives for REV (default
#          HEAD) in the repo at DIR (default .), and on stderr one line "release-version: <tag>: <why>".
#            port              <upstream>-mavericks.N from the declared upstream file (else
#                              UPSTREAM_VERSION), via version.sh MODE (auto|local, default auto);
#                              an untracked upstream file is first made by a tracked
#                              build/derive-upstream-version.sh or scripts/derive-upstream-version.sh.
#            self-upstream-date  self-upstream-version.sh's YYYYMMDD.N.
#            date-semver       self-upstream-version.sh --prefix v0.0.: v0.0.YYYYMMDD.N.
#            counter           v<L>.N for line L, line 1 of the upstream file (X.Y); N is one more than
#                              the largest N among the v<L>.N tags merged into REV, else 1.
#            semver            the step (major, minor or patch) that the one-word kind file in
#                              release-notes/[<short>/]next or <step tag> names, from the newest
#                              semver tag merged into REV (none: v0.0.0); no kind is the patch step.
#          --no-derive reads an already prepared upstream file and never runs product derivation scripts.
#          A missing prepared upstream file exits 1 with no version output.
#          --metadata-out writes a new typed sidecar from this same calculation; stdout stays the version.
#          The release decision is version.sh RELEASE for ports, not-applicable for other schemes.
#          --previous prints instead the newest tag of the scheme's shape merged into REV, excluding
#          the derived tag (semver excludes none), or nothing. A tag's shape is versioning.sh --shape's:
#          port *-mavericks.N; self-upstream-date YYYYMMDD.N; date-semver v0.0.YYYYMMDD.N; counter
#          vX.Y.Z; semver vX.Y.Z or X.Y.Z. Order is lib.sh's comparison_key/ver_cmp.
#          Exit 2 on a usage error, a non-repo, a shallow clone, an unknown REV, or a REV other than
#          HEAD for a scheme that reads the tree (port, counter, semver); 1 when versioning.sh refuses
#          or the scheme cannot derive.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Versioning"
# spec: tests/release-version-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib.sh"          # numeric(), ver_cmp(), comparison_key()

usage() { echo "usage: release-version.sh --product SHORT [--root DIR] [--ref REV] [--mode auto|local] [--previous] [--no-derive] [--metadata-out NEW_FILE]" >&2; exit 2; }

ROOT="."; REF="HEAD"; MODE="auto"; PRODUCT=""; PREVIOUS=no; DERIVE=yes; METADATA=; release_decision=not-applicable
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || usage; ROOT="${2%/}"; shift 2 ;;
    --ref) [ $# -ge 2 ] || usage; REF="$2"; shift 2 ;;
    --mode) [ $# -ge 2 ] || usage; MODE="$2"; shift 2 ;;
    --product) [ $# -ge 2 ] || usage; PRODUCT="$2"; shift 2 ;;
    --previous) PREVIOUS=yes; shift ;;
    --no-derive) DERIVE=no; shift ;;
    --metadata-out) [ $# -ge 2 ] && [ -n "$2" ] || usage; METADATA=$2; shift 2 ;;
    *) echo "release-version: unknown option $1" >&2; usage ;;
  esac
done
[ -n "$PRODUCT" ] || usage
if [ -n "$METADATA" ]; then
  [ "$PREVIOUS" = no ] || usage
  [ ! -e "$METADATA" ] && [ ! -L "$METADATA" ] || { echo 'release-version: metadata output already exists' >&2;exit 2; }
  case "$METADATA" in /*);;*)METADATA=$PWD/$METADATA;;esac
  metadata_parent=$(CDPATH='' cd "$(dirname "$METADATA")" && pwd -P) || exit 2
  METADATA=$metadata_parent/$(basename "$METADATA")
fi
case "$MODE" in auto|local) : ;; *) echo "release-version: --mode must be auto or local" >&2; usage ;; esac

git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 || {
  echo "release-version: $ROOT is not a git repository" >&2
  exit 2
}
if [ "$(git -C "$ROOT" rev-parse --is-shallow-repository)" = true ]; then
  echo "release-version: the repo at $ROOT is a shallow clone, which hides the history and tags the version comes from" >&2
  echo "    release work needs fetch-depth: 0 and visible tags" >&2
  exit 2
fi
rev="$(git -C "$ROOT" rev-parse --verify -q "$REF^{commit}" 2>/dev/null)" || {
  echo "release-version: --ref '$REF' is not a revision of the repo at $ROOT" >&2
  exit 2
}

newest_tag() {   # $1 = file of tags, $2 = a tag to skip; prints the newest by lib.sh's order, or nothing
  _best_tag=""; _best_key=""
  while IFS= read -r _t; do
    [ "$_t" = "$2" ] && continue
    _k="$(comparison_key "${_t#v}")"
    numeric "$_k" || continue
    if [ -z "$_best_key" ] || [ "$(ver_cmp "$_k" "$_best_key")" = 1 ]; then _best_key="$_k"; _best_tag="$_t"; fi
  done < "$1"
  [ -z "$_best_tag" ] || printf '%s\n' "$_best_tag"
}

_tmp="${TMPDIR:-/tmp}"
work="$(mktemp -d "${_tmp%/}/release-version.XXXXXX")"; pending_meta=
trap 'rc=$?;rm -rf "$work";[ -z "$pending_meta" ] || rm -f "$pending_meta";exit "$rc"' EXIT

# spec: tests/release-version-test.sh -- a failed tag query is distinct from a complete empty history.
read_merged_tags() {
  git -C "$ROOT" tag --merged "$rev" > "$work/tags" || {
    echo "release-version: could not read merged release tags for $rev" >&2
    exit 2
  }
}
select_scheme_tags() {
  read_merged_tags
  LC_ALL=C SHAPE="$shape" awk '$0 ~ ENVIRON["SHAPE"]' "$work/tags" > "$work/shape" || exit 2
}

sh "$SELF/versioning.sh" --root "$ROOT" --product "$PRODUCT" > "$work/decl" || exit 1
scheme="$(cut -f1 "$work/decl")"
upfile="$(cut -f2 "$work/decl")"

case "$scheme" in
  port|counter|semver)
    [ "$rev" = "$(git -C "$ROOT" rev-parse HEAD)" ] || {
      echo "release-version: $scheme reads the working tree, so --ref must be HEAD (got '$REF')" >&2
      exit 2
    } ;;
esac

[ -n "$upfile" ] || upfile=UPSTREAM_VERSION
shape="$(sh "$SELF/versioning.sh" --shape "$scheme")"
case "$scheme" in
  port)
    ROOT_ABS="$(cd "$ROOT" && pwd)"
    if [ "$DERIVE" = yes ] && ! git -C "$ROOT" ls-files --error-unmatch -- "$upfile" >/dev/null 2>&1; then
      for d in build/derive-upstream-version.sh scripts/derive-upstream-version.sh; do
        if git -C "$ROOT" ls-files --error-unmatch -- "$d" >/dev/null 2>&1; then
          (cd "$ROOT_ABS" && MAVERICKS_ROOT="$ROOT_ABS" SHIPYARD_SCRIPTS="$SELF" sh "$d" >"$work/derive" 2>&1) || { cat "$work/derive" >&2; exit 1; }
          break
        fi
      done
    fi
    [ -f "$ROOT_ABS/$upfile" ] || {
      if [ "$DERIVE" = no ]; then
        echo "release-version: prepared upstream input $upfile is missing; --no-derive does not run product derivation scripts" >&2
      else
        echo "release-version: $PRODUCT is a port and $upfile does not exist, and no tracked derive-upstream-version.sh makes it" >&2
      fi
      exit 1
    }
    up="$(tr -d '[:space:]' < "$ROOT_ABS/$upfile")"
    [ -n "$up" ] || { echo "release-version: $upfile is empty" >&2; exit 1; }
    ( unset MAVERICKS_TAGS; MAVERICKS_ROOT="$ROOT_ABS" MAVERICKS_UPSTREAM_FILE="$ROOT_ABS/$upfile" sh "$SELF/version.sh" "$MODE" ) > "$work/v" || exit 1
    tag="$(sed -n 's/^FULL=//p' "$work/v")"
    [ -n "$tag" ] || { echo "release-version: $PRODUCT: version.sh printed no FULL= line" >&2; exit 1; }
    if [ -n "$METADATA" ]; then
      [ "$(grep -c '^RELEASE=' "$work/v")" = 1 ] || { echo 'release-version: version.sh did not return one valid RELEASE decision' >&2;exit 1; }
      release_decision=$(sed -n 's/^RELEASE=//p' "$work/v")
      case "$release_decision" in yes|no);;*)echo 'release-version: version.sh did not return one valid RELEASE decision' >&2;exit 1;;esac
    fi
    case "$MODE" in
      auto) if [ "${tag##*.}" = 1 ] && [ -z "$(git -C "$ROOT" tag --list "$tag")" ]; then why="upstream $up has no -mavericks tag yet"; else why="upstream $up, current $tag"; fi ;;
      local) why="upstream $up, one past the newest -mavericks tag" ;;
    esac
    ;;
  self-upstream-date|date-semver)
    pfx=""; [ "$scheme" = date-semver ] && pfx="v0.0."
    _rc=0; sh "$SELF/self-upstream-version.sh" --root "$ROOT" --ref "$rev" --prefix "$pfx" >"$work/v" 2>"$work/e" || _rc=$?
    [ "$_rc" = 0 ] || { cat "$work/e" >&2; exit "$_rc"; }
    tag="$(cat "$work/v")"
    why="$(tail -n 1 "$work/e" | sed "s/^self-upstream-version: $tag: //")"
    ;;
  counter)
    [ -f "$ROOT/$upfile" ] || { echo "release-version: counter: $upfile does not exist" >&2; exit 1; }
    line="$(sed -n '1p' "$ROOT/$upfile" | tr -d '[:space:]')"
    case "$line" in
      [0-9]*.[0-9]*) case "$line" in *[!0-9.]*|*.*.*|.*|*.) line="" ;; esac ;;
      *) line="" ;;
    esac
    [ -n "$line" ] || {
      echo "release-version: counter: line 1 of $upfile must be X.Y (digits, one dot), got '$(sed -n '1p' "$ROOT/$upfile")'" >&2
      exit 1
    }
    read_merged_tags
    maxn="$(LINE="$line" awk '
      BEGIN { p = "v" ENVIRON["LINE"] "."; max = 0 }
      index($0, p) == 1 { r = substr($0, length(p) + 1); if (r ~ /^[1-9][0-9]*$/ && r + 0 > max) max = r + 0 }
      END { print max }' "$work/tags")"
    tag="v$line.$((maxn + 1))"
    if [ "$maxn" = 0 ]; then why="no v$line tag merged into $REF yet"; else why="v$line.$maxn is the newest v$line tag merged into $REF"; fi
    ;;
  semver)
    select_scheme_tags
    base="$(newest_tag "$work/shape" "")"
    if [ "$PREVIOUS" = yes ]; then [ -z "$base" ] || printf '%s\n' "$base"; exit 0; fi
    pfx=""; case "$base" in v*) pfx=v ;; esac
    [ -n "$base" ] || { base=v0.0.0; pfx=v; }
    IFS=. read -r bx by bz <<EOF
${base#v}
EOF
    step_major="$pfx$((bx + 1)).0.0"; step_minor="$pfx$bx.$((by + 1)).0"; step_patch="$pfx$bx.$by.$((bz + 1))"
    nr="$ROOT/release-notes"; [ ! -d "$nr/$PRODUCT" ] || nr="$nr/$PRODUCT"
    rel="${nr#"$ROOT"/}"
    found=""; nfound=0; tag=""; where=""; kindword=""
    for dir in next "$step_major" "$step_minor" "$step_patch"; do
      [ -f "$nr/$dir/kind" ] || continue
      word="$(awk '
        NR == 1 { l = $0; gsub(/\r/, "", l); sub(/^[[:space:]]+/, "", l); sub(/[[:space:]]+$/, "", l); w = l; next }
        /[^[:space:]]/ { extra = 1 }
        END { if (!extra && (w == "major" || w == "minor" || w == "patch")) print w }' "$nr/$dir/kind")"
      [ -n "$word" ] || {
        echo "release-version: $rel/$dir/kind must be one word, major, minor or patch" >&2
        exit 1
      }
      case "$word" in major) want_tag="$step_major" ;; minor) want_tag="$step_minor" ;; *) want_tag="$step_patch" ;; esac
      if [ "$dir" != next ] && [ "$dir" != "$want_tag" ]; then
        if [ "$dir" = "$step_major" ]; then dirstep=major; elif [ "$dir" = "$step_minor" ]; then dirstep=minor; else dirstep=patch; fi
        echo "release-version: $rel/$dir/kind says $word, but $dir is the $dirstep step from $base; the $word step is $want_tag" >&2
        exit 1
      fi
      nfound=$((nfound + 1)); found="$found $rel/$dir/kind"; tag="$want_tag"; where="$dir"; kindword="$word"
    done
    if [ "$nfound" -gt 1 ]; then
      echo "release-version: more than one kind is committed:$found; keep one" >&2
      exit 1
    fi
    if [ "$nfound" = 0 ]; then
      tag="$step_patch"
      why="no kind declared, so the patch step from $base; a publishing run refuses it"
    elif [ "$where" = next ]; then
      why="the $kindword step from $base, per $rel/next/kind — rename $rel/next to $rel/$tag before you commit"
    else
      why="the $kindword step from $base, per $rel/$where/kind"
    fi
    ;;
esac

# spec: tests/release-version-test.sh -- the declared scheme controls the released version shape even when an upstream pin looks like a date.
if ! sh "$SELF/versioning.sh" --validate "$scheme" "$tag"; then
  printf 'release-version: version does not match declared scheme %s\n' "$scheme" >&2
  exit 1
fi

if [ "$PREVIOUS" = yes ]; then
  select_scheme_tags
  newest_tag "$work/shape" "$tag"
  exit 0
fi

# spec: tests/release-version-test.sh -- publish metadata only after successful resolution; do not derive a second version or infer RELEASE from a tag name.
if [ -n "$METADATA" ]; then
  printf 'schema\tshipyard-policy/v1\n' > "$work/metadata"
  metadata_identity() {
    printf 'identity\t%s\t' "$1" >> "$work/metadata"
    printf '%s' "$2" | sh "$SELF/policy/format.sh" encode >> "$work/metadata"
    printf '\n' >> "$work/metadata"
  }
  metadata_identity scope release-version-result
  metadata_identity scheme "$scheme"
  metadata_identity mode "$MODE"
  metadata_identity version "$tag"
  metadata_identity release "$release_decision"
  printf 'end\t5\n' >> "$work/metadata"
  sh "$SELF/policy/format.sh" validate "$work/metadata" || exit 2
  pending_meta=$(mktemp "$METADATA.pending.XXXXXX") || exit 2
  cp "$work/metadata" "$pending_meta" || exit 2
  [ ! -e "$METADATA" ] && [ ! -L "$METADATA" ] || exit 2
  ln "$pending_meta" "$METADATA" || exit 2
  rm -f "$pending_meta"
  pending_meta=
fi
echo "release-version: $tag: $why" >&2
printf '%s\n' "$tag"
