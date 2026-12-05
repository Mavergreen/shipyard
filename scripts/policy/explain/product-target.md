# product-target

State: implemented for package scaffolds with a declared build host. Set the scaffold fact `build-host` to `linux` or `modern-macos`. The owned build workflow targets Mac OS X 10.9 from that runner, while the product recipe remains editable. The emitted configuration is initialization evidence. A finished package, updater and compatibility proof are measured later.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:2 (8–12)

Binding: One upstream becomes a 10.9-compatible package with Sparkle through the shared helper/release shape. Linux or modern-Mac CI builds exclude a 10.9 build runner; local developer builds remain first-class.

> Mavergreen repos (`github.com/Mavergreen/*`, checked out as `mavergreen-*`) each build one upstream thing into a **Mac OS X 10.9
> (Mavericks)**-compatible `.pkg` with a **Sparkle** auto-updater, on a Linux or modern-Mac runner,
> with **no 10.9 build runner anywhere**. They share a CMake/Renovate helper (`Mavergreen/shipyard`)
> and a common release/versioning shape. This skill is the family's conventions plus the judgment calls
> that copying one repo can't teach.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
