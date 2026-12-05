#!/bin/sh
# platform: host-agnostic
#   usage: assert_update_trusted.sh --pkg PKG --signature SIG --verifier ED25519_VERIFY
#                                   [--pubkey B64] [--allow-key-change --key-change-reason REASON]
#          Messages go to stderr. Exit 0 trusted, 1 not, 2 usage.
#          --pubkey B64          the pkg installs no updater; name the key installed clients trust
#                                 yourself.
#          --allow-key-change    a deliberate hard switch that installed clients will NOT follow;
#                                 the signature must then verify against the new key. Pass the
#                                 workflow's public explanation as --key-change-reason.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A signature must
#       satisfy the clients ALREADY INSTALLED" -- a Sparkle client verifies against the SUPublicEDKey
#       of the updater it HAS, which came from the pkg the feed offered LAST TIME, not the repo's
#       .pub and not the key the new pkg ships; ed25519-sign's own self-check can't see a mismatch
#       (it only checks against the public half of the key it was handed). So: read SUFeedURL from
#       the new pkg's updater, fetch that live feed's enclosure pkg, and verify SIG against THAT
#       pkg's updater key. No live feed yet (404, or a file:// that isn't there) is a first release,
#       checked against the new pkg's own key; a feed that can't be READ fails closed rather than
#       guess "first release". A new pkg shipping a different key, signed by the live one, is a
#       bridge release -- trusted, with a notice that the NEXT release must be signed by the new key.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec /bin/sh "$SELF/policy/sparkle-client-trust.sh" "$@"
