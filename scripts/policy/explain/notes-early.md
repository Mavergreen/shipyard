# notes-early

State: implemented for the source-bound Mac release preflight. Tier: workflow.

`workflow/linux-gates.sh --contract notes-early` follows required Linux
prerequisites before each Mac job in the release workflow. It recognizes a
required direct call to the installed `release-notes.sh` after the candidate
checkout and Shipyard installation. The tag and version arguments come from
the same earlier `release-version.sh` output. The generator performs its
normal sentence and body validation. The Linux path propagates gate failure
before allocating the Mac runner.

Run `sh /path/to/shipyard/scripts/check-linux-preflight.sh` from the product
checkout to check the three Linux release gates together. A caller of
`family-conventions.yml` opts in to the same command with
`with: {linux-preflight: true}`.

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

### release-notes:21 (1737–1741)

Binding: Finding: notes-sentence/notes-early: validate changes/rebuild/notice sentences and registered requires version, never trim failures, check before committing and on publishing Linux gate.

>   **Every sentence is checked by `check-release-sentence.sh`** (`changes/*`, `rebuild`, `notice`; its
>   header lists every rule, one per line, and its test holds the cases, so they are not restated here),
>   and `requires/<short>` is checked as a registered short name plus a version. A file that fails is
>   refused, never trimmed. A publishing run's `check-release-version.sh` refuses the same sentences, so
>   `version-check` fails before any macOS job starts. Check each file before committing it:

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
