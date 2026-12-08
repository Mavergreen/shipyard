#!/bin/sh
# platform: host-agnostic
#   usage: declared-state.sh [repo-root]
#          Prints what this product declares itself to BE, for release purposes: one line per entry,
#          "<name><TAB><path>" or "<name><TAB><path>:<KEY>", in declaration order. No section, or no
#          INGREDIENTS.md: exit 0 silently -- a repo that has not migrated is not an error. A
#          MALFORMED entry is fatal (exit 1) and names itself: a declaration nobody can read must not
#          become a digest.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a
#       declared state, not an event" -- this reads INGREDIENTS.md's "## Declared state" section (one
#       entry per line, in the same shape as "## Conformance deviations", parsed by deviations.sh, so
#       one file means one thing): "- <canonical-name>: <path>" (the whole file's contents,
#       whitespace-trimmed) or "- <canonical-name>: <path>:<KEY>" (the value assigned to KEY inside
#       that file). Whether an entry is named `upstream` follows ## Versioning (versioning.sh): a
#       port must declare one, the upstream it wraps; semver must not, since its version is tags plus
#       release-notes' kind and no file holds it; counter, self-upstream-date and date-semver may
#       declare their line file; with no ## Versioning, one is required. Names are canonical and stable:
#       renaming a pin FILE must not change the digest, so the digest is keyed on the name, never the
#       path. This section is AUTHORITATIVE for release identity, and deliberately a SUBSET of the
#       prose table above it in INGREDIENTS.md, which documents everything baked in including things
#       that must never cut a release (bats; an SDK pinned by hash that will never move).
set -eu
root="${1:-.}"
[ -f "$root/INGREDIENTS.md" ] || exit 0
# spec: SKILL.md "A release is a declared state, not an event" (QUEUE 232) -- only a port has an
#       external upstream; the schemes come from every ## Versioning entry, so one port among them
#       requires the entry and one semver refuses it
schemes="$(sh "$(cd "$(dirname "$0")" && pwd)/versioning.sh" --root "$root" | cut -f2 | tr '\n' ' ')" || exit 1

sed -n '/^## Declared state/,/^## /p' "$root/INGREDIENTS.md" | awk -v schemes=" $schemes" '
  /^- *[^:]+:/ {
    line = $0; sub(/^- */, "", line)
    i = index(line, ":"); name = substr(line, 1, i - 1); rest = substr(line, i + 1)
    sub(/^ */, "", rest); sub(/ *$/, "", rest)
    gsub(/ /, "", name)

    if (name !~ /^[a-z0-9][a-z0-9._-]*$/) {
      print "declared-state.sh: \"" name "\" is not a canonical name (lowercase, digits, . _ -)" > "/dev/stderr"
      bad = 1; next
    }
    if (rest == "") {
      print "declared-state.sh: \"" name "\" declares no path" > "/dev/stderr"
      bad = 1; next
    }
    if (name in seen) {
      print "declared-state.sh: \"" name "\" is declared twice -- one name, one value" > "/dev/stderr"
      bad = 1; next
    }
    seen[name] = 1
    if (name == "upstream") { has_upstream = 1 }
    printf "%s\t%s\n", name, rest
    n++
    next
  }
  END {
    need = (schemes ~ / port / || schemes ~ /^ *$/)
    if (n > 0 && need && !has_upstream) {
      print "declared-state.sh: no \"upstream\" entry -- a port declares the upstream version file it" > "/dev/stderr"
      print "  wraps (and a repo with no ## Versioning must declare one)" > "/dev/stderr"
      bad = 1
    }
    if (has_upstream && schemes ~ / semver /) {
      print "declared-state.sh: \"upstream\" is declared, but ## Versioning says semver, whose version is" > "/dev/stderr"
      print "  the newest tag stepped by release-notes/next/kind, so no file holds it -- drop the entry;" > "/dev/stderr"
      print "  the other entries are the ingredients, and release-needed.sh --own-code sees the code" > "/dev/stderr"
      bad = 1
    }
    if (bad) exit 1
  }
'
