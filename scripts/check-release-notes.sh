#!/bin/sh
# platform: host-agnostic
#   usage: check-release-notes.sh <file> <version>
#          Is this file the family's release body for this exact version? Used twice: release-notes.sh
#          self-checks what it just generated, and publish-release.yml checks what it is about to
#          publish -- so a repo that regresses to a hand-rolled body still cannot ship one.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes" --
#       the shape is small on purpose (it has to pass for every product, from a Go toolchain to a
#       kext), so it asserts only what a reader is entitled to: the release says which version it is,
#       and says what changed. Six products once published "Automated release for Mac OS X 10.9
#       (Mavericks)." as their entire notes, for every release including Renovate-driven repackages
#       whose only reason to exist was an ingredient bump; that body passes no check here.
set -eu
f="${1:?check-release-notes: notes file required}"
ver="${2:?check-release-notes: version required}"

fail() { echo "check-release-notes: $1" >&2; exit 1; }

[ -f "$f" ] || fail "no such file: $f"
[ -s "$f" ] || fail "$f is empty; a release body must say something"
[ -n "$(tr -d '[:space:]' < "$f")" ] || fail "$f is empty apart from whitespace"

awk '{ l = $0; sub(/\r$/, "", l); sub(/[ \t]+$/, "", l); if (l == "<!-- edited by a human -->") f = 1 } END { exit !f }' "$f" \
  && fail "$f still carries the human-edit mark '<!-- edited by a human -->'; release-notes.sh strips it, so this body was not composed by release-notes.sh"

first="$(sed -n '1{s/[[:space:]]*$//;p;}' "$f")"
case "$first" in
  '## '*) ;;
  *) fail "the first line of $f is not a '## ' title: $first" ;;
esac

# spec: tests/check-release-notes-test.sh -- the title must name THIS version, or a copied file
#       under a new tag is invisible (every other check passes, and the release announces its
#       predecessor). A leading "v" is not part of the version -- shipyard's tag is v1.0.209 but its
#       generated title reads "## Shipyard 1.0.209" -- so either spelling is accepted; a stale
#       version still fails either way. Guarded with [ -n "$bare" ]: a glob alternative built from an
#       empty string, `*""*`, matches ANY string in every shell tested here, so a degenerate "v"
#       version would silently turn this whole check into a no-op instead of failing loudly.
names_version() {
  [ -n "$1" ] && [ "$1" != v ] || return 1
  case "$first" in *" $1"|*" ($1)")return 0;;*)return 1;;esac
}
bare=${ver#v}
if ! names_version "$ver" && ! names_version "$bare";then
  case "$bare" in
    [0-9]*)names_version "v$bare" || fail "the title does not name $ver: $first";;
    *)fail "the title does not name $ver: $first";;
  esac
fi

# spec: scripts/policy/explain/notes-location.md -- explicitly titled standing product documentation belongs in README.
misplaced="$(LC_ALL=C awk '
  function standing(text) {
    sub(/[ \t]+$/, "", text)
    return tolower(text) ~ /^(installation|install steps|usage|known limits|known limitations)$/
  }
  {
    line=$0
    sub(/\r$/, "", line)
    if (match(line, /^ +/) && RLENGTH <= 3) line=substr(line, RLENGTH+1)
    if (comment || (fence == "" && line ~ /^<!--/)) {
      comment=(line !~ /-->/)
      previous=""
      next
    }
    if (match(line, /^(```+|~~~+)/)) {
      delimiter=substr(line, 1, 1)
      if (fence == "") {
        fence=delimiter
        width=RLENGTH
      } else if (delimiter == fence && RLENGTH >= width && substr(line, RLENGTH+1) ~ /^[ \t]*$/) {
        fence=""
      }
      previous=""
      next
    }
    if (fence != "") next
    if (match(line, /^#+[ \t]/) && RLENGTH <= 7) {
      sub(/^#+[ \t]+/, "", line)
      sub(/[ \t]+#+[ \t]*$/, "", line)
      if (standing(line)) { print line; exit }
    } else if (line ~ /^(=+|-+)[ \t]*$/ && standing(previous)) {
      print previous
      exit
    }
    previous=line
  }
' "$f")" || fail "could not inspect release notes headings"
[ -z "$misplaced" ] || fail "move the '$misplaced' section to README.md"

# spec: tests/check-release-notes-test.sh -- a composed body owns its one title, including when it incorporates historical prose.
LC_ALL=C awk '
 {sub(/[[:space:]]*$/, "")}
 NR==1 {title=$0;next}
 $0==title {duplicate=1}
 END{exit duplicate?1:0}
' "$f" || fail "duplicate release title: $first"

grep -q '^### What changed[[:space:]]*$' "$f" \
  || fail "$f has no '### What changed' section; every release says what changed, even a repackage"

# spec: tests/check-release-notes-test.sh -- a heading with nothing under it is worse than no
#       heading: it promises a section and delivers none. The '## ' title line is not itself a
#       section requiring a body (validated separately above), so it only resets tracking; '### '
#       subsections are what must have non-blank content before the next heading, a '---' rule, or
#       end of file.
t="$(mktemp "${TMPDIR:-/tmp}/crn.XXXXXX")"
trap 'rm -f "$t"' EXIT
awk '
  /^### / {
    if (head != "" && body == 0) { print head; exit 1 }
    head = $0; body = 0; next
  }
  /^##[^#]/ { if (head != "" && body == 0) { print head; exit 1 } head = ""; body = 0; next }
  /^---[[:space:]]*$/ { if (head != "" && body == 0) { print head; exit 1 } head = ""; body = 0; next }
  /[^[:space:]]/ { body = 1 }
  END { if (head != "" && body == 0) { print head; exit 1 } }
' "$f" > "$t" || {
  empty="$(cat "$t" 2>/dev/null || true)"
  fail "section is empty: ${empty:-<unknown>}"
}

# spec: tests/check-release-notes-test.sh -- a moved ingredient links where its change is
#       described, or says why nothing does; a removed or now-computed pin moved nothing upstream.
awk '
  /^### Build ingredients[[:space:]]*$/ { in_ing = 1; next }
  /^##/ || /^---[[:space:]]*$/ { in_ing = 0; next }
  in_ing && /^- / {
    if ($0 ~ /\[[^]]+\]\(https?:\/\/[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?([\/?#][^[:space:]()]*)?\)\)?[ \t]*$/) next
    if ($0 ~ / \(no change notes: [^[:space:])].*\)[ \t]*$/) next
    if ($0 ~ /: removed$/ || $0 ~ /: still used, now computed rather than pinned \(was .+\)$/) next
    print; exit 1
  }
' "$f" > "$t" || {
  bare="$(cat "$t" 2>/dev/null || true)"
  pin="$(printf '%s' "$bare" | sed -n 's/^- \*\*\(.*\)\*\*:.*/\1/p')"
  fail "the Build ingredients bullet for ${pin:-<unknown>} says nothing about where its change is described: $bare
  fix: give that pin a link source -- a Renovate customManager (github-releases or github-tags) that captures it, or a REPO=https://github.com/<owner>/<repo>.git beside its REF/TAG/VERSION -- or declare why it has none under INGREDIENTS.md's ## Conformance deviations as '- unlinked:<pin path>[:KEY]: <reason>'"
}

echo "check-release-notes: ok — $f is the family shape for $ver"
