# key-scan-before-publish

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/sign_and_appcast.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `sparkle-updater:20` (lines 2229–2237): - **The signing key never meets a command line or a trace.** A public repo's Actions logs are public, and GitHub masks only the *literal* secret: a trace, a slice or a re-encoding goes out as-is. `sign_and_appcast.sh` feeds the key to `ed25
- `sparkle-updater:21` (lines 2238–2252): - **Every signing run proves its logs don't carry the key — before publishing.** A signing product's `release.yml` calls `scan-for-key.yml` between the job that signs and `publish-release.yml` (the snippet is at the top of that workflow): i
- `sparkle-updater:22` (lines 2253–2261): - **A signature must satisfy the clients ALREADY INSTALLED — checked before the appcast exists.** A Sparkle client verifies against the `SUPublicEDKey` of the updater it has, which came from the pkg the feed offered last time: not the repo'
- `sparkle-updater:23` (lines 2262–2266): - **Changing a product's key** (e.g. moving to the org-wide key): ship the new `.pub` in a **bridge release signed with the OLD key** — the check passes and says the next release needs the new key — then switch `SPARKLE_PRIVATE_KEY` after i
- `family-conventions-checked-not-just-written-down:16` (lines 3369–3369): | **12.** A workflow that runs `sign_and_appcast.sh` has some workflow calling `scan-for-key.yml`, on a non-comment line; and every call to `sign_and_appcast.sh` passes `--product` and `--feed-dir` and redirects nothing (`>`, other than `2>

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
