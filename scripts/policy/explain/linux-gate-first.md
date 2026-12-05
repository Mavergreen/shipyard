# linux-gate-first

State: implemented in the workflow tier and used by conventions check 38.

`workflow/linux-gates.sh` reads frozen workflow source and resolves matrix
runner labels with the same native reader used by the Mac runner checks.
Each applicable Mac or Xcode job needs an Ubuntu or qualifying shared
workflow job through prerequisites. Conventions check 38 verifies that
dependency chain. The workflow proof also verifies failure propagation. The check also follows local
reusable workflows, verifies their complete runner inventory and checks
callable-only workflows through their callers. A local dependency chain
that can bypass prerequisite failure cannot supply this guarantee.
Existing grandfathered entries apply to their exact repository and job.
The installed shared Linux workflow catalog identifies which Shipyard reusable
workflow paths qualify at supported v1 references. Its test binds each path
to a callable workflow in this source tree and checks that every authored
job runs on Ubuntu. Workflow execution at a particular remote ref requires
its own evidence.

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

Binding: Finding:  linux-gate-first/notes-early: shared workflow counts as Linux dependency but conventions alone does not prove notes, so both required; Mac build still writes shipped notes; revisit runner economics or last macOS job leaving.

> A call to a shipyard reusable workflow counts as a Linux job, so `needs: [conventions]` alone passes
> the check; it does not run the notes, which is the failure the rule was written for, so a release
> workflow needs both. The macOS build still writes the notes it ships; the `ver` job's copy only proves
> they generate. **Why:** macfuse's release dispatch spent 3 macOS minutes failing only on a release-note
> sentence's word count, and recaulk's runs failed in Linux-checkable steps, on the same day
> (2026-11-24). **What it costs:** one more Linux job, and a few seconds of latency before the macOS job
> queues. **Revisit when** GitHub changes macOS runner availability or pricing, or the family's last
> macOS job leaves.

### family-conventions-checked-not-just-written-down:40 (3425–3425)

Binding: Finding:  linux-gate-first: check38 every Mac/Xcode job/local reusable transitively needs qualifying Ubuntu or shared/local all-Linux workflow; workflow_call-only exempt, per-job grandfather but no deviation.

> | **38.** Every job in `.github/workflows/*.yml` whose `runs-on` names a `macos-*` or `xcode-*` runner (read as check 36 reads it), or that calls a local reusable workflow (`./.github/workflows/<file>.yml`) holding one, has in its `needs:`, directly or through other jobs' `needs:`, a job on an `ubuntu-*` runner (every matrix entry `ubuntu-*`), a call to a shipyard reusable workflow (`Mavergreen/shipyard/.github/workflows/…`), or a call to a local reusable workflow whose every job runs on `ubuntu-*`. A file whose only trigger is `workflow_call` is skipped: its caller is held to the rule. A self-hosted runner or a `runs-on` expression is not Linux. Grandfathered per job as `linux-gate <repo> <workflow file>:<job>`; no deviation excuses it | A macOS job is the family's scarcest minute, and one that starts before anything cheap has run spends it failing on what Linux would have caught: macfuse's release dispatch spent 3 macOS minutes failing only on a release-note sentence's word count, and recaulk's runs failed in checks that need no Mac. See "Linux gate first", above |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
