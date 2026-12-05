# large-package-components

State: implemented for the static package layout when a distribution declares numbered parts.

Contract: Products over4GiB use ordered disjoint components in one archive after base. First product component carries identity/manifest/scripts; parts numbered from2 use identifier.part-N, no scripts or helper registration. Uninstall forgets part receipts. Revisit only on demonstrated10.9 acceptance of a component over4GiB.

Home: `scripts/set_install_floor.sh` and `scripts/policy/rules/artifact.sh`.

The shared component writer rejected an aggregate of 4,294,967,296 bytes
from two 2 GiB files on Mavericks with pinned Stevedore 20261202.1.
It exited 2 before producing a package. The multipart writer checks the
ordered component identities, script-free additional parts, and disjoint
installed file paths. Exactly one regular product manifest must install from
the first product component, even when a later part has its own install
location. Validation uses the package reader's native namespace listing.
The artifact gate reads the completed Distribution and its actual component
metadata. It verifies that the base and primary precede the numbered parts,
that no part is conditionally disabled, and that the primary owns the regular
manifest in the validated installed namespace. Each declared part is
script-free. Packages without numbered parts receive `not-applicable` from
this layout adapter.

With the same pinned writer on 10.9.5, a synthetic archive carrying two
disjoint 2 GiB files and a 183-byte manifest assembled successfully. Its
Distribution lists base, primary and `.part-2` in order at floor 10.9.5. Only
the primary product component contains a script and manifest. The public
package reader reconstructed both 2 GiB files byte for byte in scratch.

The packaged helper fixture verifies that uninstall selects the product
receipt and the matching `.part-N` receipt identifiers. A full install and
uninstall of a genuinely split large product on the target remains open.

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
