# sdk-short-derived

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/sdk-pins.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sdk-pinning-checked-on-what-ships:9 (2355–2358)

Binding: Finding: sdk-short-derived: sdk plus lowercased version with dots replaced hyphens; pkg id dev.mavergreen.longboat.<short>, all callers share helper.

> **An SDK product's short name** is `sdk` and its version with dots as hyphens, lowercased: 10.9 is
> `sdk10-9`, 11.3 `sdk11-3`, 26.1 `sdk26-1`, 10.4u `sdk10-4u`, and its pkg identifier is
> `dev.mavergreen.longboat.<short name>`. `shipyard_sdk_short` is the one place that rule lives;
> anything naming an SDK product calls it.

### stage-product-sh-the-one-way-to-get-install-scripts:6 (3056–3067)

Binding: Finding: install-requires/sdk-short-derived: toolchains require shared sdk10-9 and SDKSettings consumers minimum Longboat version; preserve legacy sdk109 links until migration; VM installs pinned CI-only Longboat before sdk install, sdk uninstall refuses dependent links.

> Require what you use, at the version that has it. The 10.9 SDK is installed once, by
> `sudo longboat sdk install 10.9`, as the product `sdk10-9`, and each toolchain's `SDKs` links to
> `../sdk10-9/SDKs` instead of shipping a copy. So clang-22's toolchains require `sdk10-9`. A product
> that reads the installed SDK's `SDKSettings.json` requires `sdk10-9>=20261024.3`, the first Longboat
> to write it; an `sdk10-9` from an older Longboat gets `sudo longboat sdk install 10.9` again. The old
> `sdk109` and `sdk113` stay installable and uninstallable, and an installed toolchain's `../sdk109/SDKs`
> still resolves, until every released toolchain requires `sdk10-9`. A `--requires`
> binds every repo whose CI installs that pkg, too: a 10.9 test that installs a toolchain first
> installs Longboat's pinned release and runs that command, as clang-22's and swift's
> `on-mavericks` jobs do. Pin it as clang-22 does: a `components/longboat/version` labelled CI only
> in `INGREDIENTS.md`, released by nothing. Longboat refuses to uninstall `sdk10-9` while a toolchain
> links into it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
