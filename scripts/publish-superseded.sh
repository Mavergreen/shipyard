#!/bin/sh
# platform: host-agnostic
#   usage: publish-superseded.sh SHA REPO_URL [--root DIR]
#          Prints superseded=yes when REPO_URL's main has a different .github/workflows/ than SHA,
#          else superseded=no; exit 2 is a usage or checkout error. GITHUB_TOKEN cannot tag a
#          commit whose workflows differ from main's (403), and main's newer push decides and
#          publishes the current state itself, so a superseded run leaves the release to it.
#          A main it cannot fetch prints superseded=no with a warning: the publish then tries.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a declared state, not an event"
set -eu
usage() { echo "usage: publish-superseded.sh SHA REPO_URL [--root DIR]" >&2; exit 2; }
[ "$#" -ge 2 ] || usage
SHA="$1"; URL="$2"; shift 2
ROOT=.
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || usage; ROOT="$2"; shift 2 ;;
    *) usage ;;
  esac
done
git -C "$ROOT" rev-parse --verify -q "$SHA^{commit}" >/dev/null || {
  echo "publish-superseded: $SHA is not a commit in $ROOT" >&2; exit 2
}
if ! git -C "$ROOT" fetch -q "$URL" refs/heads/main 2>/dev/null; then
  echo "::warning::could not fetch main from $URL, so whether a newer push supersedes $SHA is unchecked" >&2
  echo superseded=no; exit 0
fi
main="$(git -C "$ROOT" rev-parse FETCH_HEAD)"
if git -C "$ROOT" diff --quiet "$SHA" "$main" -- .github/workflows; then
  echo superseded=no
else
  echo "::notice::main is now ${main%"${main#???????}"}, whose .github/workflows/ differs from $SHA's, so GitHub would refuse this tag (403); the run for main's newer push publishes the current state instead" >&2
  echo superseded=yes
fi
