# action-version-current

State: implemented for generated workflows in new repository scaffolds.

Shipyard parses each generated workflow before exposing the scaffold and checks
official GitHub Actions step references against its reviewed per-action major
catalog. The same native reader runs during a scaffold check. The catalog
records checkout v7, cache v6, upload-artifact v7 and download-artifact v8.
Catalog changes can be reviewed with a template update.
[Checkout](https://github.com/actions/checkout/releases/tag/v7)
[Cache](https://github.com/actions/cache/releases/tag/v6)
[Upload artifact](https://github.com/actions/upload-artifact/releases/tag/v7)
[Download artifact](https://github.com/actions/download-artifact/releases/tag/v8)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:22 (1087–1088)

Binding: Finding:  linux-build/macos-blocker: build on ubuntu, macOS late job uses specified runner/fallback; NEW action-version-current: new repos actions/*@v7 as source snapshot policy.

> - Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback
>   `macos-15`); `actions/*@v7` on new repos.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
