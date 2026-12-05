# placeholder-registered

State: implemented for explicitly declared placeholder changes and the shared configure denylist.

Run `sh scripts/policy/placeholder-registration.sh ICON_ROOT BASE HEAD ICON`
to check the exact changed ICNS bytes and the registry in the reviewed commit.
If the icon and registry live in separate repositories, pass the shared registry
checkout and reviewed commit as the final two arguments. The report records
both versions and the icon checksum. The caller declares the intent to use a
placeholder. The operation derives the changed bytes and verifies registration.

The shared configure gate still checks the shipped registry even when a caller
supplies an additional list. Both the main app and updater call the same guard
and retain the explicit generic icon opt-ins. The historical OpenSSH stand-in
matches the registered SHA-256.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### app-icons-forced-decision-no-unopted-placeholders:3 (2323–2328)

Binding: Finding: placeholder-registered: generated placeholder sha256 added in same change, shared rejector covers main and updater icon paths.

> This gate exists because an agent-generated solid-colour stand-in once shipped in a product as if it
> were real artwork, waved off as a "minor" follow-up. **If you generate a placeholder icon, register
> its sha256 in `placeholder-icons.sha256`** in the same change — then the product cannot build a
> release until real artwork (a different hash) replaces it, or someone opts in on purpose. Both icon
> entry points call the shared `mavericks_reject_placeholder_icon`, so neither the main-app nor the
> updater path can smuggle one through.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
