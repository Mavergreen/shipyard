# layout-retirement

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

The published CMake packages `4.4.5-mavericks.2` and `4.5.1-mavericks.3`
install the same registered `dev.mavergreen.cmake` manifest at
`/usr/local/mavergreen/cmake/mavergreen.plist`. The three command paths, updater
app, LaunchAgent, and feed match. The unnormalized set of 209 packaged file and
link paths under the product's `bin/` and the external application and library
roots also matches. The versioned `share/cmake-4.4` directory becomes
`share/cmake-4.5` inside the same product tree. [Earlier CMake release](https://github.com/Mavergreen/cmake/releases/tag/4.4.5-mavericks.2),
[later CMake release](https://github.com/Mavergreen/cmake/releases/tag/4.5.1-mavericks.3).

The later release workflow exercises installation in a Mavericks guest and
on an Apple Silicon runner. That scope establishes current-layout test routes.
A future public layout move needs an explicit supported predecessor scope and
a tracked retirement plan with its exit condition. The September flag-day
retirement commit records that there were no existing installations to
migrate at the time. [CMake release workflow](https://github.com/Mavergreen/cmake/blob/85818b20441cfcfa5c5df07b343d3bd427e45917/.github/workflows/release.yml),
[flag-day retirement](https://github.com/Mavergreen/shipyard/commit/8eadddcb6d1d905ced9a24aaeaeabdab9fe6db34).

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
