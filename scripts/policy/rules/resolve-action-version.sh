#!/bin/sh
# platform: host-agnostic
#   usage: resolve-action-version.sh <ref> [repo-url]
#          What shipyard version is a consumer's `uses: Mavergreen/shipyard/...@<ref>` actually
#          getting? An EXACT pin (v1.0.126) already IS the version, no network. A MOVING tag (v1) is
#          dereferenced against the remote for the immutable v*.*.* tag pointing at the same commit.
#          Anything else -- a raw SHA, a branch, an unreleased tag -- names no release and FAILS
#          rather than invent a number; the caller falls back to the line and says why.
# platform: a GitHub Action's own checkout is a TARBALL with no .git, so release-version.sh's
#           tag-counting derivation cannot run there.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "shipyard: consume
#       its facilities, never hand-roll them" -- resolving from the pinned ref is what ends the
#       anonymous install: every consumer's installed shipyard used to report "1.0" regardless of
#       @<ref>. A committed stamp is not an option either: check 7 fails a tracked VERSION.
set -eu
ref="${1:?resolve-action-version: ref required}"
url="${2:-https://github.com/Mavergreen/shipyard}"

# spec: tests/resolve-action-version-test.sh -- an exact ref is the complete vX.Y.Z form.
if printf '%s\n' "$ref" | LC_ALL=C awk 'NR==1 && /^v[0-9]+\.[0-9]+\.[0-9]+$/ {ok=1} END{exit !ok || NR!=1}';then
  printf '%s\n' "${ref#v}"
  exit 0
fi

# spec: tests/resolve-action-version-test.sh -- prefer the peeled commit and require one immutable release in the selected line.
refs=$(GIT_TERMINAL_PROMPT=0 git ls-remote --tags -- "$url" 2>/dev/null) || {
  echo "resolve-action-version: cannot read tags from $url" >&2;exit 1; }
RESOLVE_ACTION_REF=$ref
export RESOLVE_ACTION_REF
result=$(printf '%s\n' "$refs" | LC_ALL=C awk '
  NF==0 {next}
  NF!=2 || (length($1)!=40 && length($1)!=64) || $1!~/^[0-9a-f]+$/ || $2!~/^refs\/tags\/.+/ || seen[$2]++ {invalid=1;next}
  {objects[$2]=$1}
  function target(tag) {
   if((tag "^{}") in objects)return objects[tag "^{}"]
   return objects[tag]
  }
  END {
   if(invalid)exit 2
   ref=ENVIRON["RESOLVE_ACTION_REF"];prefix="refs/tags/";tip=target(prefix ref)
   if(tip=="")exit 3
   line=(ref~/^v[0-9]+(\.[0-9]+)?$/ ? prefix ref "." : prefix)
   for(tag in objects) {
    if(tag!~/^refs\/tags\/v[0-9]+\.[0-9]+\.[0-9]+$/ || index(tag,line)!=1 || target(tag)!=tip)continue
    version=substr(tag,length(prefix)+2);matched++
   }
   if(matched!=1)exit (matched?4:3)
   print version
  }
') || {
  status=$?
  case "$status" in
    2) echo "resolve-action-version: invalid tag inventory from $url" >&2;;
    4) echo "resolve-action-version: multiple release versions match ref $ref" >&2;;
    *) echo "resolve-action-version: no vX.Y.Z release matches ref $ref" >&2;;
  esac
  exit 1
}
printf '%s\n' "$result"
