# link-ownership

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### groups-lines-and-selection:6 (2953–2954)

Binding: Finding:  link-ownership: link/select refuse another group owner or non-helper farm path, identify owner; never overwrite.

> - **A name owned by another group is an error, never an overwrite.** `link` and `select` refuse,
>   naming the owner — and refuse a farm path that is not the helper's link at all.

### groups-lines-and-selection:7 (2956–2960)

Binding: Finding:  link-ownership/selection-preserved: derive link owner from target with only selection files as farm state; system-replace own state separate; revisit independent bare-name selections.

> Ownership is derived from each link's target, not recorded, so there is no database to drift: the
> selection files are the only state the link farm depends on (system-replace keeps its own, under
> `var/system-replace/<product>/`). A product with one line is a group of one, so adding a
> second line later is a new product joining the group, not a rename. Reconsider when a group's
> members need different bare names selected independently (one line's `go` with another's `gofmt`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
