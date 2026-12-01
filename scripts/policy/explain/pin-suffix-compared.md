# pin-suffix-compared

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `renovate-automerge:25` (lines 662–665): **Automerge policy: if it builds and passes, it ships** — patch, minor **and** major alike. The build is the gate (`ignoreTests: false`), and breakage that gets through is fixed forward in a `-mavericks.N+1` release, which costs less than a
- `renovate-automerge:26` (lines 667–669): **Restrict automerge only where a bad bump would BUILD FINE AND BE WRONG** — the case a green build cannot catch — and say so in the rule's `description`. `check-family-conventions.sh` fails an automerge rule with no description: unexplaine
- `renovate-automerge:27` (lines 671–675): The live example: swift-toolchain gates minor/major Swift bumps because `LLVM_BRANCH` is `swift/release/<minor>` and must follow, which no regex can infer; left alone it builds the new Swift against the old LLVM build support and succeeds. 
- `renovate-automerge:28` (lines 677–677): **Manager rules** (what to track, not whether to automerge):
- `renovate-automerge:29` (lines 679–692): ```json "customManagers": [{ "customType": "regex", "managerFilePatterns": ["/^UPSTREAM_VERSION$/"], "matchStrings": ["^(?<currentValue>.+?)\\s*$"], "depNameTemplate": "acme/foo", "datasourceTemplate": "github-tags", "extractVersionTemplate
- `renovate-automerge:30` (lines 694–694): - Use **`managerFilePatterns`** (regex-delimited `"/^UPSTREAM_VERSION$/"`), not the deprecated `fileMatch`.
- `renovate-automerge:31` (lines 695–696): - Pick the datasource for how upstream ships: `github-tags` (+`extractVersionTemplate` to strip `v`), `golang-version`, `git-refs`/`currentDigest` for a raw commit, etc.
- `renovate-automerge:32` (lines 697–698): - Track the pin in a dedicated bare file (`UPSTREAM_VERSION` = `1.4.2`) matched whole-file, **or** an inline value carrying a marker comment (`… # some-marker`) when it lives in a shared file.
- `renovate-automerge:33` (lines 699–705): - **A pin on a sibling's `-mavericks.N` release needs versioning that compares N:** `"versioningTemplate": "regex:^(?<major>\\d+)\\.(?<minor>\\d+)\\.(?<patch>\\d+)-mavericks\\.(?<build>\\d+)$"`. Renovate's default versioning coerces the suf
- `renovate-automerge:34` (lines 707–713): **This customManager is the release trigger** — it's how the package auto-updates when upstream does: Renovate bumps the pin → the green-gated build merges → the workflow cuts the release. Author it to fit how upstream publishes; if no stan
- `family-conventions-checked-not-just-written-down:18` (lines 3371–3371): | **13.** A Renovate manager whose captured pin ends in `-mavericks.N` has a `regex:` versioning that captures N | Default versioning coerces `-mavericks.N` away, so every repackage compares equal and the pin never moves — silently, with th

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
