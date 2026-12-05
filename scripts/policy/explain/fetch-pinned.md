# fetch-pinned

State: implemented for authored build and test fetch operands.

Runner: `shipyard-check` uses `scripts/policy/rules/fetch-pinned.sh`.
Legacy family check 28 uses the same native command readers. Tier: checkout.

The reader locates fetch commands in shell, workflow, Dockerfile, and CMake
source. Release tools must select a tag or endpoint explicitly. Command
arguments for package installs and container images are checked for a
`latest` selector. Scoped `unpinned` declarations preserve the authored
reason for an intentional canary. The checkout gate freezes the tracked
sources it reads.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:35 (3420–3420)

Binding: Finding:  fetch-pinned: check28 rejects latest/tagless fetches/install/images across tracked build/test files, scoped unpinned path reason+revisit exception; feed URL or install hint without fetch exempt.

> | **28.** Nothing a build or test fetches is taken as whatever is newest: no tagless `gh release download`, no `gh release view` of another repo without a tag, no fetch command (`curl`, `wget`, `shipyard_curl`) or `gh api` on a `/releases/latest` URL, no `@latest` install (`npm install`, `npx`, `go install`, `pipx`, `cargo install`, `uvx`), no `:latest` image (`FROM`, `image:`, `docker pull/run`) — in `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt`, `*.bats` and Dockerfiles, tests included, comments excepted — unless INGREDIENTS.md's `## Conformance deviations` declares `- unpinned:<path>: <why it must be the newest, and when to reconsider>` | A pin in a file a Renovate manager tracks makes every change a commit with CI attached; "latest" lets someone else's release change this repo's results with no commit to blame. It drifted exactly that way: python-315's CI installed longboat's latest, shipyard's on-target job python-315's latest, and `sign_and_appcast.sh` signed every family release with the latest `ed25519` pkg, unverified (all 2026-10-18). A feed URL, an install hint or an end-user `install.sh` names a newest-release URL without fetching it at build time, so only a fetch command's line counts |

### new-project-checklist:9 (3839–3849)

Binding: Finding:  ingredient-tracked/repackage-caller/ingredient-changes-reported/fetch-pinned: file pins + managers for baked inputs, documented untracked reason, repackage caller only if file pins; CI-only tools pinned and managed without repackage, exclude them from trigger/cache, wire pin check and notes.

> 8. If the repo bakes in build ingredients (anything it's built WITH, not the upstream it ports): make
>    each pin a **file**, give each a Renovate customManager, add the `repackage-on-ingredient-bump`
>    caller, and record the lot in `INGREDIENTS.md` — including any ingredient you deliberately left
>    untracked and why. No file-based ingredient pins → no caller (say that in `INGREDIENTS.md` too).
>    A tool a build or test only installs (a test's compiler, longboat) is pinned the same way, with a
>    Renovate manager but no repackage, and listed as CI only; check 28 fails a fetch of whatever is
>    newest. Where a repackage trigger or a cache key watches `components/**`, exclude that pin
>    (`'!components/longboat/**'`), or its every bump cuts a release and empties the cache (rust,
>    2026-10-18).
>    Wire `ingredient-notes.sh` into the notes step and `check-ingredient-pins.sh` into CI so releases
>    state which ingredient moved.

Run `shipyard-check --list` for the current registry state.
