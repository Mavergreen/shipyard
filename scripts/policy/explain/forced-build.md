# forced-build

State: implemented by the shared same-tree action.

Runner: `scripts/policy/workflow/same-tree-force.sh`. Tier: workflow.

The action passes its event, the workflow dispatch's `full-build` input and
the release decision into the same-tree producer. Scheduled runs and forced
dispatches stop before any reuse lookup. Ordinary runs may reuse with the
exact release decisions `false` and `no`.

Run `sh scripts/policy/workflow/same-tree-force.sh schedule false no` to
inspect the verdict without contacting GitHub. The ordinary action applies
the same check before calling the reuse reader.

Evidence: `tests/same-tree-action-test.sh` and `tests/same-tree-green-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### skip-a-build-of-a-tree-that-is-already-green:5 (1364–1367)

Binding: Finding: forced-build: scheduled/full-build forcing value overrides real publish decision, schedules should refresh caches.

> **Forcing a build:** any `publish` value other than exactly `false` or `no` builds, so pass a forcing
> value in front of the real one:
> `publish: ${{ (github.event_name == 'schedule' || inputs.full-build) && 'build' || steps.ver.outputs.publish }}`.
> A scheduled run should force a build like this, so main's caches stay fresh.

Run `shipyard-check --list` to discover this workflow contract.
