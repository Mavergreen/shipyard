#!/bin/sh
# platform: host-agnostic
#   usage: fetch_pinned_source.sh REPO DIGEST SHA256 DEST
#          fetch_pinned_source.sh --url REPO DIGEST
#          fetch_pinned_source.sh --release-archive URL VERSION SHA256 TOP DEST
#          The family's tarball-source supply-chain boundary, for a build that must run where there is
#          no git: OS X 10.9 has none without Xcode's Command Line Tools. REPO is a GitHub repository
#          (https://github.com/OWNER/NAME, with or without .git), DIGEST its pinned commit (40 hex
#          digits), SHA256 the pinned digest of GitHub's tarball of that commit, which --url prints
#          (https://codeload.github.com/OWNER/NAME/tar.gz/DIGEST). The tarball is fetched once into
#          ${MAVERICKS_SOURCE_CACHE:-$HOME/Library/Caches/mavericks-sources} and verified by
#          mavericks_fetch.sh's shipyard_fetch_verified: fail closed, a mismatch deleted and its SHA-256
#          printed. Then DEST is REPLACED by a fresh extraction: the tarball's one top-level directory,
#          NAME-DIGEST, with its files, modes and symlinks as GitHub wrote them, plus
#          DEST/.mavergreen-source, one line "REPO DIGEST SHA256". Fresh on every call, so a caller that
#          patches the tree starts from upstream's bytes. Extracted into a temp dir beside DEST; then the
#          old DEST is moved aside, the new one renamed in, and the old one removed. A failed fetch or
#          extraction, a failed rename or an INT or TERM before the new tree is in place leaves DEST as it
#          was (not atomic: between the two renames DEST is briefly absent). Progress goes to
#          stderr; stdout stays empty (--url prints only the URL). Exit 1 on a failed fetch, checksum or
#          extraction, 2 on a usage error. MAVERICKS_CODELOAD replaces https://codeload.github.com (the
#          tests serve a file:// tree).
#          --release-archive verifies a named release archive instead of a GitHub commit.
#          URL is HTTPS or a local file URI; VERSION is its release identity and TOP its
#          expected single root directory. SHA256 is the archive digest, never a commit.
#          Its source marker explicitly names release-archive and the release version.
#          Prefix either extraction form with --local-archive FILE to verify and extract retained bytes offline.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
exec sh "$SELF/policy/fetch-pinned-source.sh" "$@"
