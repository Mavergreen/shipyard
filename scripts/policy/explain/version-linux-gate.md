# version-linux-gate

State: implemented as a workflow-tier check in `scripts/policy/workflow/linux-gates.sh`.

The shared Linux preflight is available from a product checkout as
`sh /path/to/shipyard/scripts/check-linux-preflight.sh`. Callers of
`family-conventions.yml` opt in with `with: {linux-preflight: true}`. The
reusable workflow runs the same command on the caller's authored source.

Ordinary Check 40c uses the shared runner facts for `version-check`. Its
runner must be one literal Ubuntu label or an Ubuntu-only resolved matrix.
The historical direct recipe still uses its command-text predicate. Use the
opt-in preflight to prove exact command and output wiring.

A release with a named version gate, Mac work, or a shared publisher requires
a successful Ubuntu `version-check` that derives the tag and gives its
publishing decision to the mandatory shared version validator. The job passes
the validated tag and decision to the publisher. Both the Mac and publishing
paths depend on that gate. The directly supported shell recipe pairs the same
default, literal, or shared derived mode in the derivation and validation.
Custom recipes with unresolved shell or output bindings report blocked. The
publisher's second version check is covered by `version-rechecked`.

The native gate also recognizes the direct port recipe in the frozen
1Password workflow. It binds the full-history producer, mode, exact
tag-existence decision, and the publisher's direct `publish` output
reference. A consumer with an indirect output route needs its own proof.

The inventory-free packaged preflight binds one required installed call to
`packaged-release-preflight.sh` after a full checkout. Its `version`, `publish`,
and `mode` outputs go to the same product’s shared publisher. A caller-defined
reconcile input is supported with the run's GitHub token at effective
`contents: read`, and the exact repository from `GITHUB_REPOSITORY`. The
version job requires both boolean dispatch inputs to default to false. The
runtime planner still checks its local origin and requires a successful
release observation before reconciliation can publish.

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

### family-conventions-checked-not-just-written-down:44 (3429–3429)

Binding: Finding:  version-linux-gate/shared-publisher-only: check40c Ubuntu version-check --publishing, consistent --mode for version checks, all Mac/Xcode and publish depend transitively, publishing restricted to publish job or its called local reusable; no exemption.

> | **40c.** `release.yml` has a job named `version-check` on an `ubuntu-*` runner (every matrix entry) with a step running `check-release-version.sh` with `--publishing`; when that job's `release-version.sh` call takes `--mode`, every `check-release-version.sh --version` call there takes it too (else it checks against `auto` and refuses every local-mode release; a `--shipping` call need not, until a repo's `--shipping` answer differs between modes); every job on a `macos-*` or `xcode-*` runner (or calling a local reusable workflow holding one) and the publish job reach it through `needs:`; and no job but the publish job (nor a local reusable workflow it calls) publishes a release itself, through an `action-gh-release` step or `gh release create` or `upload`. No deviation or grandfathered line excuses it | The version and notes check needs no Mac, and a macOS job that starts before it spends the family's scarcest minute on a release `publish-release.yml` will refuse. A release published any other way skips the publish gate's second check. See "Linux gate first" and "Release notes" |

### new-project-checklist:6 (3827–3831)

Binding: Finding:  release-model-declared/version-derived/version-linux-gate/release-concurrency: shared version, nonmain publish guard, Linux gate and run_id/PR concurrency. RULING old gh release create superseded by shared publish-release action, preserve token/no PAT.

> 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
>    `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
>    `needs:` of every macOS job and the publish job (checks 40b, 40c); `gh release create`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
>    `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
>    RUNNING run, not the QUEUED one, and the gate rejects it.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
