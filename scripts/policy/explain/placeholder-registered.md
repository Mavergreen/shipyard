# placeholder-registered

State: planned. The shared configure check rejects registered hashes. The
same-change registration requirement also needs evidence that edited artwork
was generated as a placeholder.

Existing or intended home: `scripts/check-preset-icons.sh`. Tier: artifact.

The shared configure gate checks the shipped registry even when a caller
supplies an additional list. A native fixture covers the main app icon and
the existing updater suite covers the same shared guard. The historical
OpenSSH stand-in matches the registered SHA-256 and is rejected with an
empty supplemental list. The fixtures exercise both explicit generic icon opt-ins.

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
