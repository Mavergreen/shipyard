#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/delete-draft-release.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/delete-draft.XXXXXX")"; trap 'rm -rf "$work"' EXIT  # template: 10.9 BSD mktemp requires one

# platform: real `gh api ... --paginate` prints one JSON array per page, concatenated -- the
#           stub mimics that by catting $GH_PAGES, which holds two page arrays.
mkdir -p "$work/bin"
cat > "$work/bin/gh" <<'SH'
#!/bin/sh
[ "${GH_FAIL:-}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
case "$*" in
  "api -X DELETE "*) echo "$4" >> "$GH_LOG" ;;
  "api repos/"*"/releases?per_page=100 --paginate") cat "$GH_PAGES" ;;
  *) echo "stub gh: unexpected: $*" >&2; exit 3 ;;
esac
SH
chmod +x "$work/bin/gh"
cat > "$work/pages" <<'JSON'
[{"id": 11, "tag_name": "1.26.8-mavericks.3", "draft": true},
 {"id": 12, "tag_name": "1.26.8-mavericks.2", "draft": false}]
[{"id": 13, "tag_name": "1.26.8-mavericks.2", "draft": true},
 {"id": 14, "tag_name": "1.26.8-mavericks.3", "draft": true},
 {"id": 15, "tag_name": "1.26.8-mavericks.30", "draft": true}]
JSON
export GH_PAGES="$work/pages" GH_LOG="$work/log"
PATH="$work/bin:$PATH"; export PATH

: > "$GH_LOG"
sh "$S" o/r 1.26.8-mavericks.3 >/dev/null
got="$(tr '\n' ' ' < "$GH_LOG")"
[ "$got" = "repos/o/r/releases/11 repos/o/r/releases/14 " ] \
  || { echo "FAIL: must delete both drafts of the tag across pages, and nothing else (not the published .2, its draft, or .30's) -- expected drafts 11 and 14 of .3 deleted, got: $got"; exit 1; }

: > "$GH_LOG"
out="$(sh "$S" o/r 1.26.8-mavericks.9)"
[ ! -s "$GH_LOG" ] || { echo "FAIL: a tag whose only release is published must delete nothing: $(cat "$GH_LOG")"; exit 1; }
printf '%s\n' "$out" | grep -q 'no draft release' || { echo "FAIL should say there was no draft: $out"; exit 1; }
: > "$GH_LOG"
sh "$S" o/r 1.26.8-mavericks.2 >/dev/null
[ "$(cat "$GH_LOG")" = "repos/o/r/releases/13" ] \
  || { echo "FAIL only .2's draft (13), never its published release (12): $(cat "$GH_LOG")"; exit 1; }

: > "$GH_LOG"
if GH_FAIL=1 sh "$S" o/r 1.26.8-mavericks.3 >/dev/null 2>&1; then
  echo "FAIL a failed listing should fail, not pass as nothing-to-clean"; exit 1
fi

# spec: scripts/delete-draft-release.sh "--run RUN_ID" -- QUEUE 387: a run's cleanup deletes only its own draft,
#       never another run's in-flight one of the same tag (a reconcile dispatch and a push build one version)
cat > "$work/pages" <<'JSON'
[{"id": 21, "tag_name": "2.0", "draft": true, "body": "notes\n\n<!-- Mavergreen-Publish-Run: 555 -->\n"},
 {"id": 22, "tag_name": "2.0", "draft": true, "body": "notes\n\n<!-- Mavergreen-Publish-Run: 5551 -->\n"},
 {"id": 23, "tag_name": "2.0", "draft": true, "body": "notes, no marker"},
 {"id": 24, "tag_name": "2.0", "draft": false, "body": "<!-- Mavergreen-Publish-Run: 555 -->"},
 {"id": 25, "tag_name": "2.1", "draft": true, "body": "<!-- Mavergreen-Publish-Run: 555 -->"}]
JSON
: > "$GH_LOG"
sh "$S" --run 555 o/r 2.0 >/dev/null
[ "$(tr '\n' ' ' < "$GH_LOG")" = "repos/o/r/releases/21 " ] \
  || { echo "FAIL: --run 555 must delete only run 555's own draft of 2.0 (21), not run 5551's, an unmarked one, a published one or another tag's: $(cat "$GH_LOG")"; exit 1; }
: > "$GH_LOG"
out="$(sh "$S" --run 777 o/r 2.0)"
[ ! -s "$GH_LOG" ] || { echo "FAIL: a run with no draft of its own deletes nothing: $(cat "$GH_LOG")"; exit 1; }
printf '%s\n' "$out" | grep -q 'no draft release' || { echo "FAIL: say there was no draft of this run's: $out"; exit 1; }
: > "$GH_LOG"
sh "$S" o/r 2.0 >/dev/null
[ "$(tr '\n' ' ' < "$GH_LOG")" = "repos/o/r/releases/21 repos/o/r/releases/22 repos/o/r/releases/23 " ] \
  || { echo "FAIL: without --run every draft of the tag still goes, as before: $(cat "$GH_LOG")"; exit 1; }
if sh "$S" --run o/r 2.0 >/dev/null 2>&1; then echo "FAIL: --run with no id must be a usage error"; exit 1; fi
: > "$GH_LOG"
if sh "$S" --run "" o/r 2.0 >/dev/null 2>&1 || [ -s "$GH_LOG" ]; then echo "FAIL: an empty --run must be refused, deleting nothing: $(cat "$GH_LOG")"; exit 1; fi

echo "PASS: delete-draft-release"
