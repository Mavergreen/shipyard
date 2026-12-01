# preset-icon-current

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-preset-icons.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### app-icons-forced-decision-no-unopted-placeholders:4 (2315–2320)

Binding: Finding: preset-icon-current: preset references vendor PNG URL and package icon glob rather than shipping vendor icon; call shared weekly and push check, invalid URL/glob fails.

> **Porthole presets' vendor icons.** A preset never ships its app's icon; it names where the user's
> Mac gets it: `ICON_URL` (a vendor-hosted PNG, fetched at install) and `ICON_GLOB` (the icon's path in
> the vendor's package, extracted from the app's container). Vendors move these, so each preset repo
> calls `preset-icons.yml@v1` with its conf on push and on a weekly schedule; its
> `check-preset-icons.sh` fails when `ICON_URL` stops serving a PNG or `ICON_GLOB` matches nothing in
> the vendor's newest package.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
