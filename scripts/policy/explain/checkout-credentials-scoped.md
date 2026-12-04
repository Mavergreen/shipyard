# checkout-credentials-scoped

State: implemented for direct checkout steps in authored workflow and composite action sources.

Contract: Read-only build/check checkout steps disable persisted GitHub credentials; write authority is scoped to explicit authenticated publish/configuration operations.

Runner: `scripts/policy/workflow/checkout-credentials.sh`.

Run `sh scripts/policy/workflow/checkout-credentials.sh --root ROOT` to inspect
the typed checkout inputs in `.github/workflows` and local composite actions
under `.github/actions`. The native rule requires explicit false
credential persistence and reads YAML comments and shell script text only as
their respective source roles. Unsupported input expressions block the result.
GitHub token authority for publishing is checked by `release-token-scoped-tag`.
Inspect third-party reusable action behavior through its producer contract.

Evidence: `tests/policy-checkout-credentials-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

Run `shipyard-check --list` to discover this workflow contract.
