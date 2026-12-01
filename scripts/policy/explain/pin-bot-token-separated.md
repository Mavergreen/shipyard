# pin-bot-token-separated

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/fetch_pinned_source.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `verifying-the-fetched-upstream-deviation-axis:1` (lines 2064–2064): ## Verifying the fetched upstream (deviation axis)
- `verifying-the-fetched-upstream-deviation-axis:2` (lines 2066–2067): Upstream source is **fetched by tag at build time, not vendored**. How you verify it depends on what upstream publishes — pick the strongest available and note the choice:
- `verifying-the-fetched-upstream-deviation-axis:3` (lines 2069–2069): | Upstream publishes… | Verify by | Example |
- `verifying-the-fetched-upstream-deviation-axis:4` (lines 2070–2070): |---|---|---|
- `verifying-the-fetched-upstream-deviation-axis:5` (lines 2071–2071): | a checksum feed/file | fetch that checksum, verify the download against it (frozen by the pinned version) | golang → go.dev `?mode=json` SHA256 |
- `verifying-the-fetched-upstream-deviation-axis:6` (lines 2072–2072): | signed artifacts | signature/identity (verifies a version that doesn't exist yet) | swift-toolchain → Apple installer signer |
- `verifying-the-fetched-upstream-deviation-axis:7` (lines 2073–2073): | a git source we clone | pin the **commit digest** and verify the checkout against it | container-tools/tailscale/ed25519 → git-refs |
- `verifying-the-fetched-upstream-deviation-axis:8` (lines 2074–2074): | a git source a native 10.9 build fetches (no git there) | pin the commit digest **and** the SHA-256 of GitHub's tarball of that commit (`fetch_pinned_source.sh`) | swift → llvm-project, swift, swift-cmark |
- `verifying-the-fetched-upstream-deviation-axis:9` (lines 2076–2077): Record the resulting digest in `SHA256SUMS` for the record even when the gate is a signature. **Don't invent a hand-maintained pinned hash when upstream already publishes one** — that's a divergence to avoid.
- `git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:1` (lines 2079–2079): ### Git sources: digest-pin, don't TOFU (and don't hand-roll the clone)
- `git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:2` (lines 2081–2085): When you build from a **git clone** (not a checksummed tarball or a signed artifact), pin the **commit digest**, not just the tag — a git tag is mutable, so a tag-only pin trusts it not to move. Use the shared **`scripts/clone_pinned.sh REP
- `git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:3` (lines 2087–2088): Renovate keeps `REF` + `DIGEST` in sync with a `git-refs`/`currentDigest` customManager, so a bump updates both and the pin auto-advances. The pin file carries both, e.g. `components/foo/version`:
- `git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:4` (lines 2090–2094): ``` REPO=https://github.com/acme/foo.git REF=v1.2.3 DIGEST=<40-hex-commit-sha> ```
- `git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:5` (lines 2095–2100): ```json { "customType": "regex", "managerFilePatterns": ["/^components/[^/]+/version$/"], "matchStrings": ["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"], "datasourceTemplate": "git
- `git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:6` (lines 2102–2105): There is deliberately **no separately-maintained artifact hash** (`golden.sha256`) and **no manual on-box "bless" step**: the commit digest *is* the reproducibility pin, Renovate bumps it, and a per-bump characterization/fingerprint of the 
- `git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:1` (lines 2107–2107): ### Git sources a 10.9 build fetches: the commit's tarball, by SHA-256
- `git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:2` (lines 2109–2114): A build that runs natively on 10.9 without the Command Line Tools has no git, so `clone_pinned.sh` is not available to it. It fetches **GitHub's tarball of the pinned commit** with **`scripts/fetch_pinned_source.sh REPO DIGEST SHA256 DEST`*
- `git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:3` (lines 2116–2131): The SHA-256 is the one hash here Renovate cannot move: it moves the commit, and the repo carries a script that writes the hash after checking, with git where git is, that the tarball holds exactly the commit's tree (swift's `scripts/pin-sou

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
