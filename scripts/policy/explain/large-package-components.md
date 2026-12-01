# large-package-components

State: planned migration; no executable enforcement is claimed.

Contract: Products over4GiB use ordered disjoint components in one archive after base. First product component carries identity/manifest/scripts; parts numbered from2 use identifier.part-N, no scripts or helper registration. Uninstall forgets part receipts. Revisit only on demonstrated10.9 acceptance of a component over4GiB.

Intended home: `scripts/set_install_floor.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-base-component-dev-mavergreen-base:3 (3032–3038)

Binding: Over4GiB uses ordered disjoint product components after base; first owns ID/manifest/scripts, later part-N from2 is script-free/unregistered; uninstall forgets receipts. Revisit demonstrated10.9 support for larger single component. Old base-no-downgrade unit remains unchanged at new:4.

> **A product over 4 GiB ships as several components in one archive**, since a component's BOM records
> its total size in 32 bits. `set_install_floor.sh` takes `--component` once per component, in order,
> after the base. The first carries the product identifier, `mavergreen.plist` and the scripts; each
> further one is a part, `<identifier>.part-<N>` from N = 2, script-free, with a payload disjoint
> from the others and unregistered with the helper. `mavergreen uninstall` forgets the parts'
> receipts with the product's.
> Revisit trigger: 10.9's installer is shown to accept a component over 4 GiB.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
