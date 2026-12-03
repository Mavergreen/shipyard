# no-tag-trigger

State: implemented checkout rule; adoption and prose retirement remain separate.

Runner: `scripts/policy/rules/workflow.sh` with the shared native model. Tier: checkout.

Every tracked or candidate root workflow forbids actual `on.push.tags` and `tags-ignore` keys, regardless of their value or an alleged exception. Unfiltered pushes (including path-only filters) also fail because they admit tag events. Branch-filtered pushes and workflows without push satisfy this property; this is not a proof of complete workflow validity or publication behavior. Unsupported event/filter structures, YAML forms, linked source, stale snapshots and incomplete readers block. Comments, run strings and unrelated nested keys do not create triggers. The historical corpus is preserved unchanged.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:2 (788–798)

Binding: Finding:  version-scheme: exactly one declared scheme per product and optional upstream file; version-derived: release-version once then distribute same result; version-linux-gate: Ubuntu version-check before macOS/publish, same mode, second check before upload; notes-required on publishing, no tag trigger.

> **Each product declares exactly one scheme, and its version is derived, never chosen.** INGREDIENTS.md's
> `## Versioning` holds `- <scheme>`, or `- <short>: <scheme>` per product when products version
> separately (golang's lines); `port` and `counter` may name their upstream file (`- <short>: port <file>`).
> `sh "$SHIPYARD_SCRIPTS/release-version.sh" --product <short> --mode "$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")"`
> is the only source of a release's version: `release.yml` calls it once and passes the result to every
> job. Two gates run `check-release-version.sh`, with the same `--mode`: `version-check`, an ubuntu
> job that every macOS job and the publish job `needs:`, and `publish-release.yml` before any upload.
> Each refuses a version that differs from the derived one, naming the mode it derived under and the
> `--mode` to pass when the other mode derives the version given; a publishing run is also refused
> without committed notes (see "Release notes"). A version chosen by hand, a check that runs only on
> macOS, and a pushed tag as a trigger are what this forbids.

### release-workflow:12 (1041–1046)

Binding: Finding:  pr-build-required/no-tag-trigger: main push, PR main, dispatch local_release entry points; no tag trigger for new repos, existing tags retired. Reconcile later no-tag-trigger rule requiring removal across all workflows.

> - Three entry points: `push: branches:[main]`, `pull_request: branches:[main]` (the automerge gate),
>   `workflow_dispatch` with a `local_release` boolean (repackage escape hatch). **A new repo adds no
>   `tags:` trigger** — tags are retired as a release input; a `workflow_dispatch` covers every case a
>   tag used to (`gh workflow run … --ref <any ref>`). Most existing product repos still carry a
>   `push: tags: ['*-mavericks.*']` trigger (checked 2026-09-26); it is legacy, to be removed, not a
>   pattern to copy.

### an-existing-tag-refuses-the-publish:2 (1590–1593)

Binding: Finding: existing-tag-refused/no-tag-trigger: any existing tag blocks including own, collision requires rebuild and redispatch, never tag trigger; revisit if needed release path returns.

> Any existing tag refuses the publish, with no exception for the run's own tag. Two runs can derive the
> same version and both build it; the loser publishes nothing and re-dispatches, since the version is
> already baked into its pkg and appcast. A pushed tag is a hand-chosen version, so no workflow triggers
> on one (check 40d). Revisit if a release path that needs a tag-triggered run returns.

### family-conventions-checked-not-just-written-down:45 (3430–3430)

Binding: Finding:  no-tag-trigger: check40d no push tags or tags-ignore in any workflow, no exemption.

> | **40d.** No workflow in `.github/workflows/` has `tags:` or `tags-ignore:` under `on: push`. A release is a push to `main` or a `workflow_dispatch`. No deviation or grandfathered line excuses it | A pushed tag is a hand-chosen version that no gate derived; tags are retired as a release trigger, and `assert_tag_publishable.sh` allows no run's own tag. See "An existing tag refuses the publish" |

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
