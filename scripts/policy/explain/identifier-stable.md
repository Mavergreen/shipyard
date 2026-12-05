# identifier-stable

State: implemented for packaged display-name changes.

Runner: `scripts/policy/product-display-identity.sh`. Tier: operation.

Run `sh scripts/policy/product-display-identity.sh PRODUCT BEFORE_PKG AFTER_PKG`
to compare the registered product, updater identities, application identifiers
and executables, and measured command, helper, LaunchAgent and icon paths.
A top-level Applications bundle may change its display filename while preserving
its internal identity. Runtime identifiers stored only in application code,
such as hostinfo settings, require separate evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### product-naming:7 (776–784)

Binding: Finding:  identifier-stable: do not rename functional IDs/executables/labels/hostinfo/helpers/assets for display; updater identity derived from registry; quote spaced app paths; registry short name identifies product directory/helper selection.

> Never rename **functional identifiers** to match the display name: bundle IDs, executable names,
> `launchd` labels, `hostinfo.SetPackage`/equivalent, internal helper bundles, and asset filenames stay
> as they are. A Sparkle updater's functional identifiers are not chosen at all: its bundle id, app name,
> update-check label and feed are derived from the product's registry line (see "Sparkle updater").
> A `.app` name with a space is fine; quote the path in shell/plists.
> What those identifiers must LOOK like — `dev.mavergreen.*`, and where a product may install — is
> checked at package time: see "Install layout and identity" below. A product's registered **short
> name** (`go126`, `openssh`, `shipyard`) is a third register, and a functional one: it names the
> product's directory and is what people type to the `mavergreen` helper.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
