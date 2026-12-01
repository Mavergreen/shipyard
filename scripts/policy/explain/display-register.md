# display-register

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/render-manifest.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### product-naming:3 (754–756)

Binding: Finding:  display-register: Mavericks Foo for bundle filename, CFBundleName/DisplayName, Sparkle PRODUCT_NAME and CONFIRM_TITLE.

> - **App identity — "Mavericks Foo"** (brand-forward, discoverable, matches the `mavericks-foo` repo name).
>   Use for: the `.app` bundle filename, `CFBundleName`/`CFBundleDisplayName`, the Sparkle updater
>   `PRODUCT_NAME` (drives "A new version of ___ is available"), and the updater `CONFIRM_TITLE`.

### product-naming:4 (757–759)

Binding: Finding:  display-register: Foo for Mavericks for pkg title, appcast channel title, README prose and release notes.

> - **Prose / longer strings — "Foo for Mavericks"** (descriptive; reads as "the real Foo, for the
>   Mavericks OS"). Use for: the `.pkg` installer `--title`, the appcast `--channel-title`, README prose,
>   and release notes.

### product-naming:5 (761–762)

Binding: Finding:  display-register: line version in prose and updater display names; explicitly not gated.

> **A line's display names carry its line version.** Prose: "Go 1.27 for Mavericks". The updater's
> `CFBundleName` (`PRODUCT_NAME`): "Mavericks Go 1.27". Not gated.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
