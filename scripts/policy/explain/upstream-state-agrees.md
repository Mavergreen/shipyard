# upstream-state-agrees

State: implemented at the release-state operation.

The shared release-state operation requires the upstream declaration to select the version input. A derived pin is admitted only by the tracked derivation declaration on the revision being read, which must name both the declared pin and the version input. The planner rejects the derived case until prepared source evidence is available.

Existing or intended home: `scripts/release-state.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-is-a-declared-state-not-an-event:4 (1391–1427)

Binding: Finding: declared-state/upstream-state-agrees: canonical name:path[:KEY] authoritative subset, exactly one upstream, match version input with both state/version callers setting same override; derived pin exception only tracked derive script naming both pin and output read at ref; ignore nonbullet and no-colon dash but parse colon bullets, fail bad name/missing path, never dash explanatory prose.

> - **A product declares its state in a `## Declared state` section of `INGREDIENTS.md`**:
>   `- <name>: <path>` or `- <name>: <path>:<KEY>`, one entry per line, names **canonical** so renaming
>   a pin file can't move the digest. Exactly one entry must be named `upstream` — the upstream version
>   file for a port, or (for a product that IS its own source) the version file it commits itself.
>   **`upstream` must name the very file `version.sh` reads**, i.e. `${MAVERICKS_UPSTREAM_FILE:-UPSTREAM_VERSION}`,
>   and `release-state.sh` **exits 2 naming both paths** when it does not. Otherwise a product could
>   track one file for its digest while the version came from another, and then publish `N+1` of the
>   *previous* upstream carrying the new upstream's contents. So a product whose upstream is not
>   `UPSTREAM_VERSION` — container-tools and tailscale (`components/<name>/version`) — must set
>   `$MAVERICKS_UPSTREAM_FILE` in **both** places it renders
>   state: wherever it calls `version.sh`, *and* wherever it calls `release-state.sh` (in `release.yml`,
>   and via `reconcile.yml`'s `upstream-file` input, which sets it for that workflow's state step).
>   Setting it in only one is the drift the check exists to catch.
>   **One exception: a derived pin.** A repo whose upstream is DERIVED from a committed pin —
>   ca-certs' `NSS_TAG`, ed25519's `UPSTREAM_COMMIT` — commits the pin, not `version.sh`'s input, so
>   `upstream` may name that pin file even though it differs from `${MAVERICKS_UPSTREAM_FILE:-UPSTREAM_VERSION}`,
>   **but only when `build/derive-upstream-version.sh` is tracked and its own text names BOTH files** —
>   the pin it reads and the file it writes. `release-state.sh` reads that script's tracked text (at
>   `--ref`, from that revision's tree, never the working tree's) to check this; if the script is
>   missing, or exists but never mentions the declared pin, it refuses exactly as it would for any
>   other mismatch. The no-drift property still holds because the version and the digest come from the
>   *same* pin, one hop apart: `derive-upstream-version.sh` turns the pin into `version.sh`'s input, so
>   a change to the pin moves both the version and the digest together, and a product can no longer
>   track one file for its digest while the version comes from an unrelated one.
>   **One list**: this section is authoritative for release identity, and is deliberately a SUBSET of
>   the file's prose table above it, which documents everything baked in — including things that must
>   never cut a release (bats; an SDK pinned by hash that will never move). `scripts/declared-state.sh`
>   parses it and documents the grammar. Inside the section, un-bulleted prose is ignored — and so is a
>   dash-line with no colon, skipped by that same rule. But a dash-line that DOES contain a colon is
>   parsed as an entry, the text before the colon its name and the rest its path: if the name doesn't
>   look canonical, the parser rejects it and `release-state.sh` fails loudly, naming the entry; if the
>   name looks canonical but the "path" resolves to nothing, `release-state.sh` still fails loudly,
>   naming the file it couldn't read. The failure mode that matters is the one that ISN'T loud: if the
>   text after the colon happens to name a file that exists, the digest silently gains an entry nobody
>   intended. So explanatory text in this section must never start with a dash — not because a dash
>   always reads as an entry, but because when it does, the failure can be the silent kind this whole
>   design exists to prevent.

### new-project-checklist:23 (3892–3913)

Binding: Finding:  declared-state/upstream-state-agrees/state-marker-format/state-idempotent/no-tag-trigger: add declaration, record digest before signing and backfill existing tagged release from tag values; align upstream file in release/reconcile or tracked derive exception; reconcile caller contents read/actions write, no tag trigger.

> 13. Declare release state (see "A release is a declared state, not an event" above): add a
>     `## Declared state` section to `INGREDIENTS.md` (`- upstream: UPSTREAM_VERSION`, or the version
>     file the product commits if it is its own source); call `release-state-record.sh --notes-file
>     dist/RELEASE_NOTES.md --digest "$(release-state.sh)"` in the build job, BEFORE
>     `sign_and_appcast.sh` — never at publish time; mark the repo's existing release once, with
>     `release-state-record.sh --tag T --digest "$(release-state.sh --ref T)"`, so the backstop's first
>     night finds it (a version match will NOT be inferred on your behalf); **if the upstream is not
>     `UPSTREAM_VERSION`** (container-tools, tailscale, golang), set `$MAVERICKS_UPSTREAM_FILE` in
>     **both** places state is rendered — the `release.yml` step that calls `release-state.sh`, and the
>     `reconcile.yml` caller's `upstream-file:` input — because `release-state.sh` exits 2 when the
>     declared `upstream` is not the file `version.sh` reads, so setting it for `version.sh` alone
>     hard-fails the backstop nightly from its first run (the one alternative: a repo whose upstream
>     is a committed pin `version.sh` never reads directly — ca-certs, ed25519 — declares `upstream`
>     as that pin instead, with a tracked `build/derive-upstream-version.sh` naming both files; see
>     "A release is a declared state, not an event" above); add the ten-line
>     `reconcile.yml` caller **with its own `permissions: {contents: read, actions: write}`** — a called
>     workflow may not ask for more than its caller grants, so a stub that omits them leaves the
>     backstop unable to read state or
>     dispatch, failing as silently as the lost release it exists to catch (the family already
>     documents this trap in `scan-for-key.yml`'s header; say it here too, because this is the caller
>     people will copy); do not add a `tags:` trigger — tags are retired as an input, and dispatch
>     covers every case they served (`gh workflow run … --ref <any ref>`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
