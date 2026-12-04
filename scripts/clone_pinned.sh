#!/bin/sh
# platform: host-agnostic
#   usage: clone_pinned.sh REPO REF DIGEST DEST
#          The family's git-source supply-chain boundary. Idempotently fetches a pinned git source
#          into a shared, mode/host-independent cache and VERIFIES the checkout is exactly the pinned
#          commit -- fail closed on any mismatch (a moved/forced tag, a MITM, a wrong ref) rather than
#          silently build other code. Consumers pin REF (the readable tag/branch label, and what the
#          version derives from) and DIGEST (the commit sha), both Renovate-managed via a
#          git-refs/currentDigest customManager, so a bump updates both together. Empty DIGEST =>
#          TOFU: trust REF's tip (a migration affordance, not the standard). ExternalProject
#          pre-creates DEST empty, so this builds in a temp sibling and atomically renames into
#          place.
# platform: with a DIGEST this fetches EXACTLY that commit -- one object, no branch tip, no history
#           walk -- so it is safe even for huge repos (llvm-project), works whether the commit is a
#           tag tip or behind a moving branch, and cannot yield anything but DIGEST (git verifies
#           fetched objects hash to it). GitHub serves any ref-reachable sha; if a server refuses a
#           bare sha this falls back to cloning REF and lets verify() reject a mismatch.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd -P)"
exec /bin/sh "$SELF/policy/rules/clone-pinned.sh" "$@"
