# layout-retirement

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-a-product-may-install:20 (3202–3210)

Binding: Finding: layout-retirement: while no users old identity/layout migration cleaned manually, installers upgrade current layout only; once real users exist rename/move needs retirement plan and exit.

> **No upgrade migrations while the family has no users.** The 2026-09-22 flag day moved every
> identifier from `dev.modernmavericks.*` to `dev.mavergreen.*` without shipping code to retire the old
> names from existing installs, because there were none to protect: a maintainer's own box is cleaned by
> hand. The move into `/usr/local/mavergreen` was the same: pkg identifiers did not change, so
> installing a moved product over its old version leaves the old files where they were, and the
> maintainer removes them by hand, once. A pkg's pre/postinstall handles upgrades from its own current
> identity and layout only. The day the family has real users, a rename or a move needs a retirement
> plan, written with its exit condition (see "A "transitional" decision without an exit task is a
> permanent one", below).

### consolidation-backlog:15 (3972–3973)

Binding: Finding:  layout-retirement: historical no-users flag-day retirement code removed; future real-user migration condition elsewhere.

> - [x] **Retire the flag-day migration** — done 2026-09-24, ahead of its exit condition: with no
>       users, nothing needed migrating, so the retirement code went from shipyard and every product

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
