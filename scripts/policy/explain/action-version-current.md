# action-version-current

State: planned; no executable enforcement is claimed.

Contract: New repository workflows use the current family actions major (v7 in this frozen source); do not silently turn the historical runner/example list into perpetual repository membership.

Intended home: `scripts/policy/workflow/model.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:22 (1087–1088)

Binding: Finding:  linux-build/macos-blocker: build on ubuntu, macOS late job uses specified runner/fallback; NEW action-version-current: new repos actions/*@v7 as source snapshot policy.

> - Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback
>   `macos-15`); `actions/*@v7` on new repos.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
