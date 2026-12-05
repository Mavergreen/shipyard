#!/bin/sh
# platform: host-agnostic
#   usage: assert_appcast_upgradeable.sh --appcast FILE --version V [--upstream-glob G | --tag-glob G]
#          --version        the release being published -- the TAG name; excluded from the tag
#                           search so a tag build compares against its PREDECESSOR, not itself.
#          --upstream-glob  scope for a repo shipping parallel upstream lines (golang: '1.26.*'), so
#                           N is compared within its own line. Searches '<G>-mavericks.*'.
#          --tag-glob       for a repo whose tags are NOT <upstream>-mavericks.N: the whole tag glob,
#                           verbatim. shipyard tags vX.Y.Z and calls this with 'v*.*.*' -- which also
#                           keeps out its moving major tag (v1). Without it the default scope finds
#                           no shipyard tag at all, and every release would take the first-release
#                           exit: the silent no-op this gate refuses. Not combinable with
#                           --upstream-glob.
#          Proves a release's Sparkle appcast will be SEEN AS AN UPGRADE by a client running the
#          previous release:
#            - <sparkle:version> is purely dotted-numeric X.Y.Z.N -- the comparator's total-order
#              domain.
#            - it agrees with the shared key for the declared release version.
#            - it is STRICTLY GREATER than the comparison key derived from the highest matching
#              predecessor tag, using the same component-wise numeric comparison as Sparkle.
#          Runs where the release tags live (the CI release job's checkout). With NO previous tag
#          (the first release) the ordering check is SKIPPED -- and SAID to be, never silently
#          passed. If tags can't be listed at all (not a git checkout) the gate FAILS rather than
#          skip.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "The Sparkle
#       comparison version must be dotted-numeric AND monotonic" -- the failure mode this catches is
#       SUStandardVersionComparator returning EQUAL for consecutive "-mavericks.N" repackages, so a
#       client reports "you're up to date". Uses lib.sh's ver_cmp (no `sort -V`, which the 10.9 box's
#       BSD sort lacks) -- the same comparator previous-release-tag.sh uses, so the two cannot
#       disagree on which tag is highest.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec /bin/sh "$SELF/policy/appcast-upgradeable.sh" "$@"
