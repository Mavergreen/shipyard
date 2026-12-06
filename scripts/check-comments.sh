#!/bin/sh
# platform: host-agnostic
#   usage: check-comments.sh [--contract ID] [path...]
#          with no paths, scans every tracked *.sh and *.yml outside a vendored
#          tree (lib/vendored.sh). A path named on
#          the command line that is not a readable file is a usage error, not
#          a silent skip -- a caller's typo'd glob must not read as "clean".
#          Violations print <file>:<line>: <line> plus a fix hint; when any
#          are found, a final "<n> comments cite no reason" line goes to
#          stderr. Exit 0 clean, 1 if any violation was found, 2 on a usage
#          error.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
selected=all
if [ "${1-}" = --contract ];then
  [ $# -ge 2 ] || { echo 'check-comments: --contract requires a contract ID' >&2;exit 2; }
  selected=$2;shift 2
  case "$selected" in comment-reason|comment-citation|comment-exceptions|comments-minimal);;*)echo "check-comments: unknown contract $selected" >&2;exit 2;;esac
fi
ROOT="$(pwd)"
REASONS="$ROOT/comment-reasons"
# spec: SKILL.md "Comments cite a reason" -- opt-in via comment-reasons keeps
#       14 consumer repos green until each has swept; the path is the REPO's, never shipyard's
#       installed prefix, since consumers run this script from there.
[ -e "$REASONS" ] || { [ ! -L "$REASONS" ] && exit 0; }
if [ ! -f "$REASONS" ] || [ -L "$REASONS" ];then
  echo 'check-comments: comment-reasons must be a regular repo-local file' >&2
  exit 2
fi
# spec: tests/check-comments-test.sh -- opt-in data can select the closed tags, never add new ones.
if ! alt="$(LC_ALL=C awk '
  /^(platform|spec)$/ {printf "%s%s", seen ? "|" : "", $0;seen=1;next}
  {bad=1}
  END{exit bad || !seen ? 2 : 0}
' "$REASONS")";then
  echo 'check-comments: comment-reasons needs one recognised tag per line (platform or spec)' >&2
  exit 2
fi

_tmp="${TMPDIR:-/tmp}"
countfile="$(mktemp "${_tmp%/}/check-comments-count.XXXXXX")"
listfile="$(mktemp "${_tmp%/}/check-comments-list.XXXXXX")"
rawfile="$(mktemp "${_tmp%/}/check-comments-raw.XXXXXX")"
offsets="$(mktemp "${_tmp%/}/check-comments-offsets.XXXXXX")"
trap 'rm -f "$countfile" "$listfile" "$rawfile" "$offsets"' EXIT

if [ "$#" -gt 0 ]; then
  # spec: SKILL.md "Comments cite a reason" -- a path NAMED on the command
  #       line is the caller's claim that it exists. Tasks 3-6 drive this script with globbed
  #       lists (scripts/[a-m]*.sh); a typo'd or non-matching glob would otherwise land here as
  #       an empty argument list that quietly scans nothing -- exit 0, no output, indistinguishable
  #       from "this directory is clean". So refuse it instead of skipping it. The silent skip
  #       kept below, in the main loop, is only for the INTERNAL git-ls-files listing, where a
  #       missing entry means the index is mid-change, not a caller's mistake.
  for f in "$@"; do
    if [ ! -f "$f" ] || [ ! -r "$f" ]; then
      echo "check-comments: not a readable file: $f" >&2
      exit 2
    fi
    printf '%s\n' "$f" >> "$listfile"
  done
else
  # platform: a bare "( ... )" subshell's exit status does not survive a pipe under set -e,
  #           and & and \ are metacharacters in a sed replacement -- either one can turn a
  #           failed or mangled listing into an empty one, exit 0.
  if ! git -C "$ROOT" -c core.quotePath=false ls-files '*.sh' '*.yml' > "$rawfile"; then
    echo "check-comments: git ls-files failed in $ROOT -- refusing to report clean having examined nothing" >&2
    exit 2
  fi
  if LC_ALL=C grep -q '^"' "$rawfile"; then
    echo 'check-comments: cannot inspect a quoted tracked comment path' >&2
    exit 2
  fi
  if ! sh "$(dirname "$0")/lib/vendored.sh" "$ROOT" < "$rawfile" > "$listfile"; then
    echo "check-comments: cannot tell which tracked files are vendored -- refusing to skip any" >&2
    exit 2
  fi
  mv "$listfile" "$rawfile"; : > "$listfile"
  while IFS= read -r rel; do
    printf '%s/%s\n' "${ROOT%/}" "$rel" >> "$listfile"
  done < "$rawfile"
fi

rc=0
while IFS= read -r f; do
  [ -f "$f" ] || continue
  awk_rc=0
  : > "$offsets"
  case "$f" in
    *.sh)
      if LC_ALL=C grep -q '#.*<<' < "$f"; then
        LC_ALL=C awk -v check=inline-comment-offsets -f "$SELF/host-tools.awk" < "$f" > "$offsets" || {
          printf 'check-comments: could not inspect shell comment boundaries in %s\n' "$f" >&2
          exit 2
        }
      fi ;;
  esac
  # spec: tests/check-comments-test.sh -- read each file literally and preserve its diagnostic path.
  COMMENT_SOURCE="$f" LC_ALL=C awk -v ALT="$alt" -v COUNTFILE="$countfile" -v SELECTED="$selected" '
    BEGIN {
      FNAME = ENVIRON["COMMENT_SOURCE"]
      split(ALT, r, "|"); for (i in r) ok[r[i]] = 1
    }

    FILENAME == ARGV[1] { split($0, position, "\t"); inline[position[1]]=position[2]; next }

    function finding(rule, remedy, projection) {
      if (SELECTED != "all" && SELECTED != rule && SELECTED != projection) return
      printf "%s:%d: %s\n    %s\n", FNAME, FNR, $0, remedy
      bad++
    }

    # spec: SKILL.md "Comments cite a reason" -- counting occurrences of a
    #       one-character needle without a separate loop at every call site: replace each with
    #       itself and let gsub report how many substitutions it made.
    function sq_count(s,   c) { c = s; return gsub(/'"'"'/, "&", c) }
    function dq_count(s,   c) { c = s; return gsub(/"/, "&", c) }

    # spec: SKILL.md "Comments cite a reason" -- a heredoc body is payload, not
    #       commentary: package-pkg.sh writes a whole script inside one. Track the terminator
    #       and skip until it closes.
    heredoc != "" {
      line = $0; sub(/^[ \t]+/, "", line)
      if (line == heredoc) heredoc = ""
      next
    }
    # spec: SKILL.md "Comments cite a reason" -- a shell cannot open a heredoc
    #       from a comment, so this must not either. A "#" line documenting the ORIGINAL bug in
    #       prose can itself contain a quoted example of the bug shape, plus an incidental
    #       contraction or possessive elsewhere on the same line -- and that extra, unrelated
    #       quote character shifts the quote-parity count below to EVEN, fooling it into treating
    #       the quoted example as a real heredoc. Counting quotes better cannot fix that; only
    #       excluding comment lines from heredoc-open detection entirely can. This check must
    #       come BEFORE the quote-aware scan below, and only when not already inside a heredoc
    #       body -- a "#" line that IS heredoc payload (package-pkg.sh writes whole scripts,
    #       comments and all, inside one) keeps being skipped by the block above.
    !/^[ \t]*#/ {
      if ($0 ~ /[^ \t]/) sawcode = 1
      # spec: SKILL.md "Comments cite a reason" -- a "<<WORD" sitting inside a
      #       quoted string, such as a bare word followed by <<EOF inside an echo argument, is
      #       not a heredoc and must not be read as one: the real incident silently ate ~120
      #       lines of a workflow file this way, exit 0, no output, indistinguishable from
      #       clean. Full shell quoting is a parser problem and
      #       out of scope, but the common shapes are not -- for every "<<" candidate on the
      #       line, count the quote characters that come before it and accept it as real only
      #       when neither kind has an odd (still-open) count there. When a real operator and a
      #       quoted fake share one line, the LAST real one wins: that is the one the shell
      #       actually opens.
      line = (FNR in inline ? substr($0, 1, inline[FNR] - 1) : $0)
      lastreal = 0; searchfrom = 1
      while ((p = index(substr(line, searchfrom), "<<")) > 0) {
        pos = searchfrom + p - 1
        prefix = substr(line, 1, pos - 1)
        if (sq_count(prefix) % 2 == 0 && dq_count(prefix) % 2 == 0 &&
            substr(line, pos) ~ /^<<-?[ ]*'"'"'?[A-Za-z_][A-Za-z0-9_]*'"'"'?/)
          lastreal = pos
        searchfrom = pos + 2
      }
      if (lastreal > 0) {
        t = substr(line, lastreal)
        sub(/^<<-?[ ]*/, "", t); gsub(/'"'"'/, "", t)
        sub(/[ \t].*$/, "", t)
        if (t != "") { heredoc = t; next }
      }
    }

    FNR == 1 && /^#!/ { next }
    !/^[ \t]*#/ { intag = 0; inusage = 0; next }

    /^[ \t]*#[ \t]*shellcheck[ \t]+[a-z][a-z-]*=[^ \t]/ { next }
    # spec: SKILL.md "Comments cite a reason" -- a continuation is recognized by
    #       indentation of its content past the label, not by the column of the leading "#":
    #       that character sits in column 1 for every left-margin comment, tag line and
    #       continuation alike, so comparing it never distinguishes them. What must be compared
    #       is where the text after "#" begins.
    /^[ \t]*#[ \t]*usage:/ {
      if (sawcode == 1) {
        finding("comment-exceptions", "a usage: block must come before the first line of code. Move the invocation contract to the header or cite a reason")
        inusage = 0
        next
      }
      inusage = 1; match($0, /^[ \t]*#[ \t]*/); usecol = RLENGTH + 1; next
    }
    inusage == 1 {
      match($0, /^[ \t]*#[ \t]*/)
      if (RLENGTH + 1 > usecol) next
      inusage = 0
    }

    {
      line = $0
      sub(/^[ \t]*#[ \t]*/, "", line)
      tag = line; sub(/:.*$/, "", tag)
      if (line ~ /^[a-z][a-z0-9_-]*:/ && tag in ok) {
        # spec: 2026-09-13-comments-cite-a-reason spec-citation-tightening -- "spec:" is defined
        #       as a POINTER to the authority, not a restatement of it: one line, no argument, no
        #       prose. 111 of 202 "spec:" tags in tests/ turned out to be the original comment
        #       with a four-character prefix, which the OLD rule accepted because it only checked
        #       the prefix -- the closed set drifting into a catch-all, the exact failure closing
        #       it was meant to prevent. So the TAG LINE ITSELF (never its continuations, which
        #       stay free-form prose) must contain something locatable: a path, a bare filename
        #       with a known extension, a YYYY-MM-DD spec name, or a numbered decision/check.
        #       "platform:" is unaffected -- it states a fact, not a pointer, so prose is correct
        #       there.
        if (tag == "spec") {
          rest = line; sub(/^spec:[ \t]*/, "", rest)
          if (rest ~ /^`?([.][.]?\/)*([.]superpowers|docs\/superpowers)\/(specs|plans|sdd)\/[^ \t`]+[.](md|markdown)([`:# \t]|$)/) {
            finding("comment-citation", "spec: cites ignored working material; cite tracked authority and keep the reason here")
            intag = 0
            next
          }
          if (rest !~ /[^ \t\/]+\/[^ \t\/]+|\.(sh|yml|md|cmake|bats)|[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]|check[ \t]+[0-9]+[a-z]*|decision[ \t]+[0-9]+|ruling[ \t]+[0-9]+|[A-Z][A-Za-z0-9]*-[A-Za-z0-9]+-[0-9]+/) {
            finding("comment-citation", "spec: needs a locatable citation, such as SKILL.md check 15 or a tracked test")
            intag = 0
            next
          }
        }
        if (tag == "platform" && line ~ /^platform:[ \t]*$/) {
          finding("comment-reason", "cite a reason after platform: record the external fact about the platform or tool")
          intag = 0
          next
        }
        intag = 1; match($0, /^[ \t]*#[ \t]*/); tagcol = RLENGTH + 1; next
      }
      if (intag == 1) {
        match($0, /^[ \t]*#[ \t]*/)
        if (RLENGTH + 1 > tagcol) next
      }
      intag = 0
      if (line ~ /^[a-z][a-z0-9_-]*:/)
        finding("comment-reason", "unknown reason \"" tag "\" -- propose a new reason to Amitai")
      else
        finding("comment-reason", "cite a reason using # platform: <an external fact> or # spec: <where the decision lives>", "comments-minimal")
    }
    END {
      if (bad > 0) {
        print bad >> COUNTFILE
        close(COUNTFILE)
        exit 1
      }
    }
  ' "$offsets" - < "$f" || awk_rc=$?
  case "$awk_rc" in 0);;1)rc=1;;*)echo "check-comments: could not inspect $f" >&2;exit 2;;esac
done < "$listfile"

n=0
[ -s "$countfile" ] && n="$(awk '{s += $1} END { print s + 0 }' "$countfile")"
[ "$n" -gt 0 ] && echo "$n comments cite no reason" >&2

exit "$rc"
