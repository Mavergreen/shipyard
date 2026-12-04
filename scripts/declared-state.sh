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
#       that file). Exactly one entry must be named `upstream`. Names are canonical and stable:
#       renaming a pin FILE must not change the digest, so the digest is keyed on the name, never the
#       path. This section is AUTHORITATIVE for release identity, and deliberately a SUBSET of the
#       prose table above it in INGREDIENTS.md, which documents everything baked in including things
#       that must never cut a release (bats; an SDK pinned by hash that will never move).
set -eu
root="${1:-.}"
ingredients=$root/INGREDIENTS.md
[ ! -L "$ingredients" ] || { echo 'declared-state.sh: INGREDIENTS.md must be a regular source file' >&2;exit 1; }
[ -f "$ingredients" ] || exit 0

LC_ALL=C awk '
  function reject(message) {
    print "declared-state.sh: " message > "/dev/stderr"
    bad=1
  }
  /^## Declared state[[:blank:]]*$/ {
    if(section++)reject("duplicate Declared state section")
    active=1;next
  }
  /^## / {active=0;next}
  active && /^-[[:blank:]]*[^:]+:/ {
    line=$0;sub(/^-[[:blank:]]*/, "", line)
    i=index(line, ":");name=substr(line, 1, i-1);rest=substr(line, i+1)
    sub(/[[:blank:]]*$/, "", name)
    sub(/^[[:blank:]]*/, "", rest);sub(/[[:blank:]]*$/, "", rest)
    if(name !~ /^[a-z0-9][a-z0-9._-]*$/) {
      reject("\"" name "\" is not a canonical name (lowercase, digits, . _ -)");next
    }
    if(rest=="") {reject("\"" name "\" declares no path");next}
    if(rest~/[\001-\037\177]/) {reject("\"" name "\" declares a control byte");next}
    count=split(rest, fields, ":");path=fields[1]
    if(path=="" || path~/(^\/|\/$|\/\/|(^|\/)\.\.?($|\/))/) {
      reject("\"" name "\" declares a path outside the product input grammar: " path);next
    }
    if(count>2 || (count==2 && fields[2]!~/^[A-Za-z_][A-Za-z0-9_]*$/)) {
      reject("\"" name "\" declares an invalid pin key: " rest);next
    }
    if(seen[name]++) {reject("\"" name "\" is declared twice -- one name, one value");next}
    rows[++n]=name "\t" rest
    next
  }
  END {
    if(n>0 && !seen["upstream"])reject("no \"upstream\" entry -- every product declares its upstream or its own version file")
    if(bad)exit 1
    for(i=1;i<=n;i++)print rows[i]
  }
' "$ingredients"
