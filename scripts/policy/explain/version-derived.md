# version-derived

State: implemented for the generated shared source-port release plan.

A newly scaffolded shared source port exports the version preflight's tag
and mode to the shared publisher. The native release plan also checks that
both the archive and release-note steps consume that one checked tag from
the same producer output. It requires the reviewed source-archive helper
for the selected product and the direct shared notes command. The source
port's deliberate release model still requires a main-branch dispatch and
the normal shared version check before any publisher can run. Other workflow
forms and downstream product consumers remain in migration.

The family conventions gate reads version utility invocations from native
workflow shell steps. A literal repeat of the same product at the root and current commit within
one step is rejected. A predecessor query and a distinct product have separate
purposes. The gate recognizes a direct call to the shared derivation while
skipping command names in prose and disabled steps.

Ordinary Check 40b also accepts the typed installed
`packaged-release-preflight.sh` decision. It requires a single packaged
producer and uses the same native Linux proof for its checked version and
publisher bindings. Combining it with a direct release-version producer
fails. The ordinary gate rejects executable calls to the named obsolete
version utilities in supported shell positions.

Runner: `scripts/policy/workflow/source-port-version.sh`, invoked by
`release-plan.sh` for the shared source-port model. Tier: operation.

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

### versioning:19 (859–865)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

### version-scaffolding-shared-wrapped:3 (1494–1495)

Binding: Finding: version-wrapper/version-derived: release workflow writes derived tag VERSION; resolve-version reads build-time value for agreement.

> - **`resolve-version.sh` stays the build-time reader of `VERSION`**, and `release.yml` writes `VERSION`
>   from the tag `release-version.sh` derived, so every build job agrees with the gates.

### release-notes:24 (1752–1754)

Binding: Finding: version-derived/notes-next-resolved: derive TAG at release commit, counter collision requires directory rename, notes commits do not move date version.

>   **Naming `<TAG>` before the release exists:** run `sh "$SHIPYARD_SCRIPTS/release-version.sh" --product
>   <short>` at the commit that will be released; for `counter`, rename the directory if another release
>   lands first. `release-notes/` is not own code, so committing the notes does not move a date version.

### the-manifest-product-mavergreen-plist:10 (2925–2925)

Binding: Finding:  manifest-generated/version-derived: version value from --version.

> | `version` | `--version` | |

### family-conventions-checked-not-just-written-down:43 (3428–3428)

Historical source excerpt from before the packaged decision was adopted.

Binding: Finding:  version-derived: check40b release.yml calls shared release-version only, disallows alternate derivers on noncomment lines, no exemption.

> | **40b.** `release.yml` calls `release-version.sh` and none of `resolve-version.sh`, `self-upstream-version.sh`, `shipyard-version.sh` or `version.sh` on a non-comment line. No deviation or grandfathered line excuses it | A version computed any other way is a hand-chosen version, however automatic it looks; the gates re-derive it with `release-version.sh`, so a second deriver can only disagree |

### new-project-checklist:6 (3827–3831)

Binding: Finding:  release-model-declared/version-derived/version-linux-gate/release-concurrency: shared version, nonmain publish guard, Linux gate and run_id/PR concurrency. RULING old gh release create superseded by shared publish-release action, preserve token/no PAT.

> 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
>    `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
>    `needs:` of every macOS job and the publish job (checks 40b, 40c); `gh release create`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
>    `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
>    RUNNING run, not the QUEUED one, and the gate rejects it.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
