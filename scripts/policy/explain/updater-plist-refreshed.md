# updater-plist-refreshed

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `MavericksSparkle.cmake`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:19 (2239–2243)

Binding: Finding: updater-plist-refreshed: configured Info.plist recopied every build through updater dependency so VERSION changes without relink.

> - **The app's `Info.plist` is refreshed on every build**, from the configured
>   `<short>-updater-Info.plist`, by a target the updater depends on. The version lives only there, not
>   in the executable, so when the copy ran only on relink, a rebuild at a new `VERSION` in the same
>   build directory kept the old one and re-offered the release it was built from
>   (`tests/updater_rebuild.bats`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
