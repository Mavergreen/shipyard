#!/bin/sh
# platform: host-agnostic
#   usage: upstream-notes.sh [--url-only] <version>          (<upstream>-mavericks.N)
#          Links upstream's own release notes, as a markdown section for the release notes (Sparkle
#          appcast <description> + GitHub Release body), when this release ships an upstream version
#          that no earlier release shipped. WHERE upstream publishes notes is per-repo, so the repo
#          answers it: build/upstream-release-notes-url.sh (or scripts/…) <upstream-version> prints
#          ONE URL.
#          Default mode prints NOTHING for a repackage, for a repo without the hook, or when the hook
#          fails -- so callers append unconditionally; it never fails a release. --url-only instead
#          reports which case it was on exit: 3 = no link is due (a repackage), 4 = this repo has no
#          hook, 5 = the hook is broken (or tags are unknowable), so a caller that cares can tell a
#          missing link from a broken one.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A new upstream
#       links upstream's own notes" -- decides whether a link is due (from the tags, never the
#       previous release, since parallel lines make the previous release's upstream not comparable)
#       BEFORE it even looks for the hook, so a repackage never needs one to exist; signal-desktop
#       shipped a new upstream with no link and nothing red because that ordering was reversed.
# spec: tests/upstream-notes-test.sh
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)"
. "$SELF/lib.sh"          # sets MAVERICKS_ROOT if unset

url_only=no; due_only=no
case "${1:-}" in
  --url-only) url_only=yes;shift ;;
  --due) due_only=yes;url_only=yes;shift ;;
esac
[ "$#" -eq 1 ] || { echo 'usage: upstream-notes.sh [--url-only] <version>' >&2; exit 2; }
ver=$1
up="${ver%-mavericks.*}"

bail() {  # $1 = --url-only exit code, $2 = message
  [ "$url_only" = yes ] || { echo "upstream-notes: $2" >&2; exit 0; }
  echo "upstream-notes: $2" >&2; exit "$1"
}

# spec: tests/upstream-notes-test.sh -- the hook argument and the other tag must be from the exact upstream line.
case "$up" in ''|[!A-Za-z0-9]*|*[!A-Za-z0-9._+-]*) bail 5 "invalid upstream version: $ver" ;; esac
[ "$up" != "$ver" ] || bail 5 "expected a Mavericks release version: $ver"
case "${ver#"$up-mavericks."}" in ''|0|*[!0-9]*) bail 5 "expected an upstream version with a numeric Mavericks release suffix: $ver" ;; esac

# platform: a pre-2.15 (2017) git does not recognize `--is-shallow-repository` and echoes the flag
#           back literally, so the comparison below tests for the literal string "true", never
#           merely a nonempty answer.
if [ "$(cd "$MAVERICKS_ROOT" && git rev-parse --is-shallow-repository 2>/dev/null)" = true ]; then
  bail 5 "$MAVERICKS_ROOT is a shallow clone, so its release tags are unknown (use fetch-depth: 0)"
fi
if ! tags="$(cd "$MAVERICKS_ROOT" && git tag --list "$up-mavericks.*")"; then
  bail 5 "cannot list release tags in $MAVERICKS_ROOT"
fi
while IFS= read -r t; do
  case "${t#"$up-mavericks."}" in ''|0|*[!0-9]*) continue ;; esac
  [ "$t" = "$ver" ] || bail 3 "$ver is a repackage of $up; no upstream link is due"
done <<EOF
$tags
EOF

if [ "$due_only" = yes ]; then printf '%s\n' "$up";exit 0;fi

hook=""
for d in build scripts; do
  if [ -f "$MAVERICKS_ROOT/$d/upstream-release-notes-url.sh" ]; then
    hook="$MAVERICKS_ROOT/$d/upstream-release-notes-url.sh"; break
  fi
done
[ -n "$hook" ] || bail 4 "no build/ or scripts/upstream-release-notes-url.sh in $MAVERICKS_ROOT"

# spec: tests/upstream-notes-test.sh -- current publication uses committed hook bytes; standalone generation remains compatible with local testing.
if [ "$url_only" = yes ]; then
  repo_root="$(CDPATH='' cd "$MAVERICKS_ROOT" && pwd -P)" || bail 5 "cannot resolve the repository root"
  hook_rel="${hook#"$MAVERICKS_ROOT"/}"
  hook_dir="$(CDPATH='' cd "$(dirname "$hook")" && pwd -P)" || bail 5 "cannot resolve the hook directory"
  revision="$(sh "$SELF/policy/git-read.sh" "$repo_root" rev-parse --verify HEAD)" || bail 5 "cannot read the current hook revision"
  tree="$(sh "$SELF/policy/git-read.sh" "$repo_root" ls-tree "$revision" -- "$hook_rel")" ||
    bail 5 "cannot inspect the committed upstream hook"
  if [ "$hook_dir" != "${repo_root%/}/${hook_rel%/*}" ] || [ -L "$hook" ] ||
    ! printf '%s\n' "$tree" | LC_ALL=C awk '$1~/^100(644|755)$/ && $2=="blob" {regular++} END{exit !(NR==1 && regular==1)}'; then
    bail 5 "$hook must be a committed regular hook for strict release notes"
  fi
  hook_snapshot="$(mktemp "${TMPDIR:-/tmp}/upstream-notes-hook.XXXXXX")" || bail 5 "cannot prepare the committed hook"
  trap 'rm -f "$hook_snapshot"' EXIT
  sh "$SELF/policy/git-read.sh" "$repo_root" show "$revision:$hook_rel" > "$hook_snapshot" ||
    bail 5 "cannot read the committed upstream hook"
  cmp -s "$hook" "$hook_snapshot" || bail 5 "$hook differs from the committed hook"
fi

if ! url="$(cd "$MAVERICKS_ROOT" && sh "$hook" "$up")"; then
  bail 5 "$hook failed for $up; omitting the upstream section"
fi
if [ "$url_only" = yes ]; then
  [ ! -L "$hook" ] && cmp -s "$hook" "$hook_snapshot" ||
    bail 5 "$hook differs from the committed hook after URL generation"
fi
# spec: tests/upstream-notes-test.sh -- refuse an empty authority, credentials, or a URL that changes Markdown structure.
if ! printf '%s\n' "$url" | LC_ALL=C awk '
  NR==1 && /^https?:\/\// && $0 !~ /[[:space:][:cntrl:]()<>"]/ &&
      !index($0, "[") && !index($0, "]") && !index($0, "\\") {
    url=$0; sub(/^https?:\/\//, "", url)
    sub(/[\/?#].*$/, "", url)
    if (url ~ /^[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?$/) valid=1
  }
  END {exit !(NR==1 && valid)}
'; then
  bail 5 "$hook did not print exactly one usable HTTP or HTTPS URL for $up; omitting the upstream section"
fi

if [ "$url_only" = yes ]; then
  printf '%s\n' "$url"
else
  printf '### Upstream\n\n- [Upstream release notes for %s](%s)\n' "$up" "$url"
fi
