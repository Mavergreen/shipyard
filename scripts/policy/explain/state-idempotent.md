# state-idempotent

State: implemented in the native digest decision consumed by release planning and reconcile. Matching published state suppresses automatic publishing while a caller’s explicit local release remains deliberate. Automated callers must repeat the decision at their actual publish boundary.

Existing or intended home: `scripts/release-state.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-release-is-a-declared-state-not-an-event:2 (1382–1385)

Binding: Finding: declared-state/state-idempotent: release realizes exact declared state, not event alone; publishing should avoid duplicating already realized state.

> A release is the realisation of a declared state, not the side effect of an event. The design spec
> was a superpowers working file and is not tracked; this section is its durable form. It changes what "should this push
> publish" means: not "did something happen" but "does a release already carry this exact state" —
> which is why publishing is idempotent rather than triggered.

### a-release-is-a-declared-state-not-an-event:5 (1428–1465)

Binding: Finding: state-marker-format/state-idempotent: canonical render/hash v1 marker appended as own paragraph before signing, common marker reader, appcast/release equality; release-needed excludes drafts, blocks unreadable marker/API failure; nightly reconcile read/dispatch only and inexpensive; dispatching release rechecks digest for race safety, human local_release remains deliberately ungated.

> - **`sh "$SHIPYARD_SCRIPTS/release-state.sh" [--root DIR] [--ref REV] [--render]` renders the
>   declaration canonically and hashes it** → `v1:sha256:<hex>` (`--render` prints the canonical bytes
>   instead, for debugging and the golden test). `release-state-record.sh --notes-file dist/RELEASE_NOTES.md
>   --digest "$(...)"` writes `Mavergreen-State: v1:sha256:<hex>` into the notes file **before
>   `sign_and_appcast.sh` runs — never at publish time.** That one file is rendered into both the
>   Sparkle appcast `<description>` and the GitHub Release body, so writing the marker before packaging
>   keeps them in agreement — `check-artifact-conformance.sh`'s `notes` check (see Release notes, "Three
>   enforcement layers", above) now asserts that equality at package time. The reason stands regardless: a
>   10.9 user's Sparkle update dialog should show the same notes the Release page shows, and a marker
>   added later would leave it one line short of that. **The marker is appended as its OWN paragraph —
>   the blank line above it is load-bearing, not cosmetic.** Markdown joins consecutive lines, so a
>   marker welded to the footer's last line renders in that same dialog as one run-on sentence ending in
>   a raw 64-character hash: `Requires Mac OS X 10.9.5 or later. All changes since 9.9p2-mavericks.5
>   Mavergreen-State: v1:sha256:3f78…`. And the marker's *shape* is read by one family rule
>   (`lib.sh`'s `state_marker`), never re-implemented per caller: while the reader and the writer
>   disagreed, an older-format marker was "nothing recorded" to `release-needed.sh` and "a CONFLICTING
>   record" to `release-state-record.sh`, which exits 3 — every migrated repo red, nightly, with no
>   self-healing path. `release-needed.sh --digest D --version V [--repo R]`
>   answers whether that state is already out — `PUBLISH`, `SKIP=already-released/<tag>`, or
>   `SKIP=unreadable-marker/<tag>` when some release records a marker in a format this shipyard cannot
>   read (see the wire-format rule below). Drafts are excluded; a `gh` failure is a failure, never a
>   decision. `reconcile.yml` is the nightly backstop that calls both and dispatches the real release
>   workflow when nothing realises the declared state — it reads and dispatches only
>   (`contents: read`, `actions: write`) and never writes a release body. **Deliberately cheap**: a
>   quiet night costs one API call per repo, not a build — a scheduled job that built each product to
>   check it would be fourteen macOS builds a night. **Idempotent only if the caller's `release.yml`
>   makes it so**: `reconcile.yml` dispatches unconditionally once `release-needed.sh` says `PUBLISH`;
>   nothing stops a second dispatch, or a reconcile run racing a push-triggered release, from also
>   answering `PUBLISH` before the first run's release lands. The dispatched run is safe from
>   double-publishing only when its own `release.yml` re-checks before it cuts a tag — gates its
>   publish decision on `release-needed.sh` (or an equivalent digest check) rather than on version.sh
>   alone. A `workflow_dispatch` mode that always cuts `N+1` (a `local_release=true` path whose
>   version.sh runs in `local` mode unconditionally, the way ed25519's does today) has no such gate:
>   it gets a new release on every dispatch, race or not, and "recomputes the same digest and stops"
>   does not hold for it. ca-certs shows the gated shape. Its `reconcile.yml` caller dispatches with
>   `dispatch-field: reconcile=true`, and `release.yml`'s `reconcile` input selects `local` mode and
>   then publishes only if `release-needed.sh` still says `PUBLISH`. A human's `local_release=true`
>   stays ungated, because choosing it by hand is the decision to publish.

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
