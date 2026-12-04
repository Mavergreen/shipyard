# repository

State: implemented in the public artifact tier.

Every shipped product manifest names a product registered to the release repository. The checker binds the repository to the checkout origin and compares its name with the product registry. Declare a reasoned exception against the package filename.

`shipyard-check --dist` reports this verdict from fresh package conformance.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-a-product-may-install:14 (3176–3176)

Binding: Finding: repository: with GITHUB_REPOSITORY every release product registry repo name matches, owner not compared; exception pkg filename.

> | `repository` | with `$GITHUB_REPOSITORY` set, every product a release ships is registered to that repo (by name; the owner is not compared) | the pkg filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
