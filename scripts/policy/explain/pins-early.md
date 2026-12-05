# pins-early

State: implemented for the source-bound Mac repackage preflight. Tier: workflow.

`workflow/linux-gates.sh --contract pins-early` resolves the authored repackage
caller and its declared release target using the shared workflow reader.
Each Mac job in that release workflow needs a Linux prerequisite that runs
the installed `check-ingredient-pins.sh` for that exact caller before taking
a Mac runner. Gate failures propagate through the dependency chain. A source
with no repackage caller is outside this contract's scope.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
