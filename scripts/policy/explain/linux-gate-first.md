# linux-gate-first

State: implemented in the workflow tier and used by conventions check 38.

Ordinary family check 38 reads the native topology of authored `.yml` and
`.yaml` workflows. A Mac or Xcode job, including a caller of a local
reusable workflow with Mac work, needs a Linux prerequisite directly or
through other jobs. A prerequisite can be an Ubuntu job, a callable local
workflow whose jobs all resolve to Ubuntu, or a workflow in the installed
shared Linux catalog at `v1` or a supported `v1.x.y` ref. The local native
model resolves supported literal runner matrices. Self-hosted or unresolved
labels cannot supply a Linux prerequisite. Call-only workflows are checked
through their local callers. A grandfathered record applies to its exact
repository, workflow and job. The `macos-runner` declaration addresses a
different check.

The strict workflow proof additionally verifies failure propagation. A
dependency that can bypass prerequisite failure cannot establish a successful
Linux gate there. Separate early gates verify that the prerequisites run the
release notes, pin, or version checks they claim. The catalog is tested
against the callable all-Ubuntu workflows in this tree. Execution at a
particular remote ref requires separate evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### linux-gate-first:2 (1143–1149)

Binding: Finding:  linux-gate-first/notes-early/pins-early: every macOS job transitively needs Linux gate running version/publish decision, release notes plus sentence/body checks, ingredient pins and family conventions before Mac.

> **Every macOS job has a Linux job in its `needs:`** (check 38), directly or through another job. That
> Linux gate runs everything host-agnostic that can fail cheaply, before any macOS runner starts: the
> run's version and publish decision, the release notes (`release-notes.sh`, which runs
> `check-release-sentence.sh` on each sentence and `check-release-notes.sh` on the body),
> `check-ingredient-pins.sh`, and the family conventions. A repo whose `ver` step and notes still run
> inside its macOS `build` moves them into a Linux `ver` job, the shape cmake, golang and most of the
> family already use, and hands their outputs on:

### linux-gate-first:3 (1151–1173)

Binding: Finding: EXAMPLE ver/conventions/build YAML illustrates linux-gate-first:2; additionally checkout credentials false and full history; no literal job name mandatory if semantics hold.

> ```yaml
>   ver:
>     runs-on: ubuntu-latest
>     outputs:
>       version: ${{ steps.ver.outputs.full }}
>       publish: ${{ steps.ver.outputs.release }}
>     steps:
>       - uses: actions/checkout@v7
>         with: { fetch-depth: 0, persist-credentials: false }
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       - id: ver
>         run: <the repo's version + publish decision, as before>
>       - run: |
>           sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "${{ steps.ver.outputs.full }}" \
>             --version "${{ steps.ver.outputs.full }}" --product <Product> --min-os 10.9.5 \
>             --out "$RUNNER_TEMP/RELEASE_NOTES.md"
>       - run: sh "$SHIPYARD_SCRIPTS/check-ingredient-pins.sh"
>   conventions:
>     uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
>   build:
>     needs: [ver, conventions]
>     runs-on: macos-26
> ```

### linux-gate-first:4 (1175–1182)

Binding: A catalog-qualified family-conventions.yml call can satisfy ordinary Check 38 topology. The release still needs its early notes controls and preserves the note-production and revisit instructions.

> A call to a shipyard reusable workflow counts as a Linux job, so `needs: [conventions]` alone passes
> the check; it does not run the notes, which is the failure the rule was written for, so a release
> workflow needs both. The macOS build still writes the notes it ships; the `ver` job's copy only proves
> they generate. **Why:** macfuse's release dispatch spent 3 macOS minutes failing only on a release-note
> sentence's word count, and recaulk's runs failed in Linux-checkable steps, on the same day
> (2026-11-24). **What it costs:** one more Linux job, and a few seconds of latency before the macOS job
> queues. **Revisit when** GitHub changes macOS runner availability or pricing, or the family's last
> macOS job leaves.

### family-conventions-checked-not-just-written-down:40 (3425–3425)

Binding: Ordinary Check 38 validates transitive Ubuntu topology for Mac and Xcode jobs and local reusable callers. The installed catalog is authoritative for shared Linux workflows at supported v1 refs. Exact grandfathered job keys apply. The strict proof separately measures failure propagation.

> | **38.** Every job in `.github/workflows/*.yml` whose `runs-on` names a `macos-*` or `xcode-*` runner (read as check 36 reads it), or that calls a local reusable workflow (`./.github/workflows/<file>.yml`) holding one, has in its `needs:`, directly or through other jobs' `needs:`, a job on an `ubuntu-*` runner (every matrix entry `ubuntu-*`), a call to a shipyard reusable workflow (`Mavergreen/shipyard/.github/workflows/…`), or a call to a local reusable workflow whose every job runs on `ubuntu-*`. A file whose only trigger is `workflow_call` is skipped: its caller is held to the rule. A self-hosted runner or a `runs-on` expression is not Linux. Grandfathered per job as `linux-gate <repo> <workflow file>:<job>`; no deviation excuses it | A macOS job is the family's scarcest minute, and one that starts before anything cheap has run spends it failing on what Linux would have caught: macfuse's release dispatch spent 3 macOS minutes failing only on a release-note sentence's word count, and recaulk's runs failed in checks that need no Mac. See "Linux gate first", above |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
