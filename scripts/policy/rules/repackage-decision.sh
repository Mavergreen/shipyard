#!/bin/sh
# platform: host-agnostic
#   usage: repackage-decision.sh
#          env in:  CHANGED (newline-separated paths changed this push)
#                   OWN_UPSTREAM_PATHS (newline/space-separated paths or path:KEY entries, may be
#                   empty)
#                   BEFORE (pre-push git rev) -- required only when a path:KEY entry's file changed
#          stdout:  DISPATCH  or  SKIP=<reason>
#          Decides whether a build-ingredient bump should DISPATCH a repackage: did the repo's OWN
#          upstream ALSO change? If so it's a new-upstream (N=1), owned by the repo's own
#          new-upstream path -> SKIP. Otherwise -> DISPATCH (workflow_dispatch computes N+1 and
#          publishes inline). An entry may be a PATH ("components/tailscale/version") or a KEY INSIDE
#          A PATH ("pins.env:SWIFT_VERSION").
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes" --
#       the path:KEY form exists because the swift repos keep every pin in one shared file
#       (pins.env), where path-level ownership cannot tell the upstream pin from an ingredient pin;
#       declaring the whole file own-upstream would skip every repackage, and declaring it not-own
#       would double-publish a Swift bump.
# spec: tests/repackage-decision-test.sh
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
die() { echo "repackage-decision: $1" >&2;exit 1; }

selectors="$(LC_ALL=C awk -f "$SELF/policy/workflow/ingredient-upstream.awk" -f /dev/stdin <<'AWK'
BEGIN {
 count=own_selectors(ENVIRON["OWN_UPSTREAM_PATHS"],owners,exclude)
 if(count<0) {print "repackage-decision: " own_error > "/dev/stderr";exit 2}
 for(i=1;i<=count;i++)print owners[i]
}
AWK
)" || exit 2

pin_value() {
 LC_ALL=C awk -v key="$2" '
    {sub(/^[ \t]*(export[ \t]+)?/, "")}
    index($0, key "=")==1 {
      value=substr($0,length(key)+2);sub(/^"/,"",value);sub(/"$/,"",value)
      print value;exit
    }
 ' "$1"
}
w=
trap '[ -z "$w" ] || rm -rf "$w"' EXIT
while IFS= read -r p; do
 [ -n "$p" ] || continue
 file="${p%%:*}"
 printf '%s\n' "${CHANGED:-}" | grep -Fxq -- "$file" || continue
 if [ "$file" = "$p" ];then echo "SKIP=own-upstream-changed";exit 0;fi
 key="${p##*:}"
 case "${BEFORE:-}" in ''|-*)die "$p names a key, so BEFORE must be a readable pre-push revision";;esac
 previous=$(sh "$SELF/policy/git-read.sh" . rev-parse --verify "$BEFORE^{commit}" 2>/dev/null) ||
  die "could not read BEFORE for $p"
 if [ -z "$w" ];then w=$(mktemp -d "${TMPDIR:-/tmp}/repackage-decision.XXXXXX") || exit 2;fi
 listing=$(sh "$SELF/policy/git-read.sh" . ls-tree "$previous" -- "$file") || die "could not inspect $file in BEFORE"
 old=
 if [ -n "$listing" ];then
  printf '%s\n' "$listing" | LC_ALL=C awk '$1~/^100(644|755)$/ && $2=="blob" {good++} END{exit !(NR==1 && good==1)}' ||
   die "$file is not a regular pin file in BEFORE"
  sh "$SELF/policy/git-read.sh" . show "$previous:$file" > "$w/old" || die "could not read $file in BEFORE"
  old=$(pin_value "$w/old" "$key") || die "could not read $key in BEFORE"
 fi
 new=
 if [ -e "$file" ] || [ -L "$file" ];then
  [ -f "$file" ] && [ ! -L "$file" ] || die "$file is not a regular pin file"
  new=$(pin_value "$file" "$key") || die "could not read $key in $file"
 fi
 if [ "$old" != "$new" ];then echo "SKIP=own-upstream-changed";exit 0;fi
done <<EOF
$selectors
EOF
echo "DISPATCH"
