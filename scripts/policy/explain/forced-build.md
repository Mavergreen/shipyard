# forced-build

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/same-tree-green.sh`. Tier: workflow.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
