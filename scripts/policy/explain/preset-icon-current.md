# preset-icon-current

State: implemented for installed Porthole presets.

Artifact conformance reads the actual installed preset config from the pkg and
matches its provider fields to the committed config. The source validator uses
the native workflow model to check a shared caller for the selected config on
push and at least weekly. The reusable workflow performs the same source check
before validating the vendor PNG and finding the configured path in the newest
vendor package.

The pkg check rejects the declared vendor icon path and a copy matching the
measured vendor PNG digest. The shared Sparkle icon belongs to the product's
registered updater. Other packaged artwork needs reliable provenance. An
authored image can be declared under `## Conformance deviations` as
`- preset-authored-art:<installed path>: sha256:<digest> <authored provenance>`.
Unresolved artwork blocks measurement. A matching vendor path or digest fails
even with an authored-art declaration.

Fixtures cover the installed config and artwork, committed caller selection,
the push and recurring trigger, and the actual vendor file path in a Debian
package. See `tests/policy-artifact-preset-source-test.sh`,
`tests/policy-preset-icon-source-test.sh` and `tests/check-preset-icons-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### app-icons-forced-decision-no-unopted-placeholders:4 (2330–2335)

Binding: Finding: preset-icon-current: preset references vendor PNG URL and package icon glob rather than shipping vendor icon; call shared weekly and push check, invalid URL/glob fails.

> **Porthole presets' vendor icons.** A preset never ships its app's icon; it names where the user's
> Mac gets it: `ICON_URL` (a vendor-hosted PNG, fetched at install) and `ICON_GLOB` (the icon's path in
> the vendor's package, extracted from the app's container). Vendors move these, so each preset repo
> calls `preset-icons.yml@v1` with its conf on push and on a weekly schedule; its
> `check-preset-icons.sh` fails when `ICON_URL` stops serving a PNG or `ICON_GLOB` matches nothing in
> the vendor's newest package.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
