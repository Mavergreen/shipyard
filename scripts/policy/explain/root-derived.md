# root-derived

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-version.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:28 (897–899)

Binding: Finding: root-derived/version-wrapper: scripts derive REPO_ROOT and source lib.sh; versions.sh reads upstream pin and falls back to version.sh auto if VERSION absent.

> - Scripts derive `REPO_ROOT` themselves and source `lib.sh`; `versions.sh` reads `GO_VERSION`-equivalent
>   from `UPSTREAM_VERSION` and falls back to `version.sh auto` when `VERSION` is absent (so a fresh checkout
>   builds without a committed `VERSION`).

### version-scaffolding-shared-wrapped:5 (1498–1501)

Binding: Finding: root-derived/shared-helper-only: wrapper sets MAVERICKS_ROOT from own location, lib only defaults it; repo helpers follow shared sourcing, never copy shared functions.

> - **`$MAVERICKS_ROOT` is the family-wide root variable** the shared logic reads. The wrapper sets it
>   from its own location (a wrapper knows its repo definitively); `lib.sh` only defaults it, since it
>   may be sourced where the root is already established. Repo-specific helpers go in the repo's
>   `lib.sh` *after* sourcing the shared one — never as a copy of a shared function.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
