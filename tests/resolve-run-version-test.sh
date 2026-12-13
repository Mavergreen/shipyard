#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Every job in a run
#       installs the same shipyard" -- a release published after the run was created is not picked,
#       one published before it is, and a failing GitHub call fails so the caller warns.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/resolve-run-version.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/resolve-run-version.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: resolve-run-version: $*"; bad=1; }
mkdir -p "$w/bin"
cat > "$w/bin/gh" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >> "$w/gh-args"
case "\$2" in
  repos/o/r/actions/runs/7) [ -f "$w/run-fails" ] && exit 1; echo 2026-12-13T10:00:00Z ;;
  repos/Mavergreen/shipyard/releases*) [ -f "$w/rels-fails" ] && exit 1; cat "$w/rels" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$w/bin/gh"
run() { PATH="$w/bin:$PATH" GITHUB_REPOSITORY=o/r GITHUB_RUN_ID=7 sh "$S" "$@"; }
cat > "$w/rels" <<'R'
v1.0.1091 2026-12-13T10:05:00Z
v1.0.1090 2026-12-13T09:59:59Z
v1.0.1089 2026-12-12T08:00:00Z
v1.0.999 2026-12-13T09:00:00Z
v2.0.0 2026-12-01T00:00:00Z
v1 2026-12-13T09:59:59Z
R
[ "$(run 1)" = 1.0.1090 ] || fail "want the newest v1 release published before the run, 1.0.1090; got '$(run 1 2>&1)'"
grep -q 'actions/runs/7 --jq .created_at' "$w/gh-args" || fail "must read the run's created_at"
grep -q 'select(.draft | not) | select(.prerelease | not)' "$w/gh-args" || fail "must skip drafts and prereleases"
printf 'v1.0.1090 2026-12-13T10:00:00Z\n' > "$w/rels"
[ "$(run 1)" = 1.0.1090 ] || fail "a release published at created_at itself is picked"
printf 'v1.0.1091 2026-12-13T10:00:01Z\n' > "$w/rels"
if run 1 >/dev/null 2>"$w/err"; then fail "with only a release published after the run, nothing may be picked"; fi
grep -q 'no v1 shipyard release was published by 2026-12-13T10:00:00Z' "$w/err" || fail "say why: $(cat "$w/err")"
: > "$w/run-fails"
if run 1 >/dev/null 2>"$w/err"; then fail "a failing run lookup must fail"; fi
grep -q 'cannot read run 7 of o/r' "$w/err" || fail "say why the run lookup failed: $(cat "$w/err")"
rm "$w/run-fails"; : > "$w/rels-fails"
if run 1 >/dev/null 2>"$w/err"; then fail "a failing release listing must fail"; fi
[ "$bad" -eq 0 ] || exit 1
echo "PASS: resolve-run-version"
