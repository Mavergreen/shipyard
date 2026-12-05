# display-register

State: implemented for the package Distribution title and its registered updater bundle labels.

Runner: `scripts/policy/display-register.sh`. Tier: operation.

Run `sh scripts/policy/display-register.sh PRODUCT DISPLAY_NOUN PKG` to
verify `Foo for Mavericks` in the installer title, with its optional release
version, and `Mavericks Foo` in the updater display fields. The native
package reader exposes the unique plain Distribution title through
`pkg_read.sh title PKG`. CMake 4.5.1-mavericks.3 passes. Shipyard v1.0.1014
uses its updater register in the installer title. README, appcast and
compiled confirmation titles require their own source or output checks.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### product-naming:3 (760–762)

Binding: Finding:  display-register: Mavericks Foo for bundle filename, CFBundleName/DisplayName, Sparkle PRODUCT_NAME and CONFIRM_TITLE.

> - **App identity — "Mavericks Foo"** (brand-forward, discoverable, matches the `mavericks-foo` repo name).
>   Use for: the `.app` bundle filename, `CFBundleName`/`CFBundleDisplayName`, the Sparkle updater
>   `PRODUCT_NAME` (drives "A new version of ___ is available"), and the updater `CONFIRM_TITLE`.

### product-naming:4 (763–765)

Binding: Finding:  display-register: Foo for Mavericks for pkg title, appcast channel title, README prose and release notes.

> - **Prose / longer strings — "Foo for Mavericks"** (descriptive; reads as "the real Foo, for the
>   Mavericks OS"). Use for: the `.pkg` installer `--title`, the appcast `--channel-title`, README prose,
>   and release notes.

### product-naming:5 (767–768)

Binding: Finding:  display-register: line version in prose and updater display names; explicitly not gated.

> **A line's display names carry its line version.** Prose: "Go 1.27 for Mavericks". The updater's
> `CFBundleName` (`PRODUCT_NAME`): "Mavericks Go 1.27". Not gated.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
