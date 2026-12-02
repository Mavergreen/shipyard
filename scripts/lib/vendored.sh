#!/bin/sh
# platform: host-agnostic
#   usage: vendored.sh <repo>          copies stdin to stdout, dropping each line whose path (the whole
#                                      line, or what follows its last tab, as in git ls-files -s) lies
#                                      under a tree <repo>/INGREDIENTS.md declares vendored
#          vendored.sh --list <repo>   prints "<path> <component>" for each vendored:<path> declaration
#          A declaration is "- vendored:<path>: <component>: <reason>" under "## Conformance deviations".
#          When deviations.sh refuses INGREDIENTS.md, the filter drops nothing and exits 2, so no gate
#          skips a tree on a declaration it cannot read.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Vendored upstream trees"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
list=no
[ "${1:-}" = --list ] && { list=yes; shift; }
[ $# -eq 1 ] || { echo "usage: vendored.sh [--list] <repo>" >&2; exit 2; }
rc=0; devs="$(sh "$here/../deviations.sh" "$1")" || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "vendored.sh: deviations.sh refuses $1/INGREDIENTS.md, so no vendored tree is skipped" >&2
  [ "$list" = yes ] || cat
  exit 2
fi
trees="$(printf '%s\n' "$devs" | awk '$1 == "vendored" {
  line=$0; sub(/^vendored /,"",line); i=index(line,":"); head=substr(line,1,i-1)
  component=head; sub(/^.* /,"",component)
  path=substr(head,1,length(head)-length(component)-1)
  print path " " component
}')"
if [ "$list" = yes ]; then
  [ -z "$trees" ] || printf '%s\n' "$trees"
  exit 0
fi
TREES="$trees" awk '
  BEGIN { n = split(ENVIRON["TREES"], t, "\n"); for (i = 1; i <= n; i++) { sub(/ [^ ]+$/, "", t[i]); if (t[i] != "") p[t[i]] = 1 } }
  {
    path = $0; k = index(path, "\t")
    while (k > 0) { path = substr(path, k + 1); k = index(path, "\t") }
    for (d in p) if (path == d || index(path, d "/") == 1) next
    print
  }'
