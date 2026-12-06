#!/bin/sh
# platform: host-agnostic
#   usage: check-host-tools.sh [--required]
#          Scans the WHOLE tracked tree, tests/ included: every *.sh, *.bats, *.bash and *.py,
#          every file git tracks as executable but a compiled one (no "#!", and a NUL byte), and
#          every file whose first line is "#!".
#          A vendored tree (lib/vendored.sh) is skipped. scripts/templates/ is skipped -- msc.sh there
#          is compared byte for byte by check 17, and base-postinstall.sh is a template
#          build-base-component.sh renders, never run as itself -- and so is any tracked script that is byte-identical to
#          $SELF/templates/<its basename>: that is a consumer's copy of one, and check 17 owns it
#          too. Each script must declare its host in its header (host-of.sh), and
#          a host-agnostic one may not run a macOS-only tool (host-tools.awk) unless the comment
#          line directly above the call says "# platform: guarded macOS-only call -- <the guard>".
#          A repo where no script declares a host has not adopted the split and passes, saying
#          so; --required makes that a failure. Exit 0 clean, 1 on a violation, 2 on a usage
#          error or when git cannot list the tree.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md check 22
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
required=0
case "$#:${1:-}" in
  0:) ;;
  1:--required) required=1 ;;
  *) echo "usage: check-host-tools.sh [--required]" >&2; exit 2 ;;
esac

_tmp="${TMPDIR:-/tmp}"
list="$(mktemp "${_tmp%/}/host-tools-list.XXXXXX")"
hits="$(mktemp "${_tmp%/}/host-tools-hits.XXXXXX")"
undeclared="$(mktemp "${_tmp%/}/host-tools-undeclared.XXXXXX")"
trap 'rm -f "$list" "$hits" "$undeclared"' EXIT
root="$(git rev-parse --show-toplevel 2>/dev/null)" ||
  { echo 'check-host-tools: cannot determine the Git checkout root' >&2; exit 2; }
CDPATH= cd -- "$root"
git -c core.quotePath=false ls-files -s > "$list" 2>/dev/null \
  || { echo "check-host-tools: git ls-files failed in $root -- refusing to report clean having examined nothing" >&2; exit 2; }
if ! LC_ALL=C awk -F '\t' 'NF != 2 || $2 ~ /^"/ {bad=1} END {exit bad}' "$list"; then
  echo 'check-host-tools: cannot inspect a quoted tracked path in the host declaration inventory' >&2
  exit 2
fi
sh "$SELF/lib/vendored.sh" . < "$list" > "$hits" \
  || { echo "check-host-tools: cannot tell which tracked files are vendored -- refusing to skip any" >&2; exit 2; }
mv "$hits" "$list"

status=0
fail() { echo "check-host-tools: $1" >&2; echo "    fix: $2" >&2; status=1; }
TAB="$(printf '\t')"
nscripts=0; nagnostic=0; nmacos=0
while IFS="$TAB" read -r meta p; do
  case "$p" in scripts/templates/*) continue ;; esac
  # spec: tests/check-host-tools-test.sh -- root filenames can resemble options or awk assignments.
  file="./$p"
  # platform: a file deleted in the worktree but not yet from the index is still listed
  [ -f "$file" ] || continue
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md check 22 -- a
  #       consumer's byte-for-byte copy of a shipyard template (check 17's build/msc.sh, e.g.) is
  #       that template's problem to declare, not this one's: declaring in the copy breaks check
  #       17 against the template, and declaring in the template breaks check 17 for every OTHER
  #       consumer's copy.
  tmpl="$SELF/templates/${p##*/}"
  [ -f "$tmpl" ] && cmp -s "$file" "$tmpl" && continue
  case "$p" in
    *.sh|*.bats|*.bash|*.py) ;;
    *) case "$meta" in
         100755' '*) [ "$(head -c 2 "$file")" = '#!' ] || LC_ALL=C tr -d '\000' < "$file" | cmp -s - "$file" || continue ;;
         *) [ "$(head -c 2 "$file")" = '#!' ] || continue ;;
       esac ;;
  esac
  nscripts=$((nscripts + 1))
  rc=0; host="$(sh "$SELF/host-of.sh" "$file")" || rc=$?
  case "$rc" in
    0) ;;
    1) printf '%s\n' "$p" >> "$undeclared"; continue ;;
    3) fail "$p declares its host more than once" "keep exactly one: # platform: host-agnostic, or # platform: macOS-only -- <why>"; continue ;;
    *) fail "$p could not be read (host-of.sh exit $rc)" "check the file's permissions"; continue ;;
  esac
  if [ "$host" = macOS-only ]; then nmacos=$((nmacos + 1)); continue; fi
  nagnostic=$((nagnostic + 1))
  # platform: macOS 26's awk exits 2 ("towc: multibyte conversion failure") on a byte its UTF-8
  #           locale cannot decode; byte-wise, any file reads.
  LC_ALL=C awk -f "$SELF/host-tools.awk" "$file" > "$hits"
  while IFS="$TAB" read -r ln tool text; do
    fail "$p:$ln: declares itself host-agnostic but runs $tool, which Linux does not have: $(printf '%s' "$text" | sed 's/^[[:space:]]*//' | cut -c1-70)" \
         "declare the file '# platform: macOS-only -- $tool', or guard the call and say so on the line above it: # platform: guarded macOS-only call -- <the guard>"
  done < "$hits"
done < "$list"

if [ "$((nagnostic + nmacos))" -eq 0 ]; then
  if [ "$required" -eq 1 ]; then
    fail "no tracked script declares a host, and --required says this repo has adopted the split ($nscripts scripts found across the whole tree)" \
         "declare each one in its header: # platform: host-agnostic, or # platform: macOS-only -- <why>"
    exit 1
  fi
  echo "check-host-tools: no tracked script declares a host -- this repo has not adopted the host split; nothing enforced ($nscripts scripts found)"
  exit 0
fi

while IFS= read -r p; do
  if grep -qE '^# platform: (host-agnostic|macOS-only)' "./$p"; then
    fail "$p has a '# platform: host-agnostic|macOS-only' line that is not an accepted declaration: it must sit in the header, match exactly '# platform: host-agnostic' (optionally ' -- <note>') or '# platform: macOS-only -- <why>', with no trailing whitespace" \
         "move it into the header, before any code: # platform: host-agnostic, or # platform: macOS-only -- <why>"
  else
    fail "$p declares no host -- an undeclared script is an error, never assumed host-agnostic" \
         "add to its header, before any code: # platform: host-agnostic, or # platform: macOS-only -- <why>"
  fi
done < "$undeclared"

[ "$status" -eq 0 ] \
  && echo "check-host-tools: ok -- $nscripts tracked scripts across the whole tree ($nagnostic host-agnostic, $nmacos macOS-only); *.cmake and workflow run: blocks are not scripts and are not scanned"
exit "$status"
