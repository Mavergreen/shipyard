# line

State: implemented. The artifact tier reads each installed manifest line,
checks it against the registered repository suffix and the release version’s
first one or two upstream components, and checks the retirement registry before
accepting a numeric line suffixed `-cross`. A reasoned `line` deviation can
exempt the matching package filename.

Remove each product from `scripts/retiring-cross-names` when its family merges
the pair. The last pair is Zig. When that list is empty, the ordinary checker
will refuse the transitional suffix for every product unless a scoped deviation
applies.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-a-product-may-install:13 (3175–3175)

Binding: Finding: line: registered line repo requires line matching repo suffix and first one/two version components, allowing retiring -cross suffix; exception pkg filename.

> | `line` | a product of a line repo (one whose registered repo ends in `-<number>`) declares a line; a lined product's line, minus a `-cross` suffix (which goes when `scripts/retiring-cross-names` is empty, at the last pair family's merge), is its repo's suffix (`golang-126`) and its version's first one or two components without the dot (`1.26.8` → `126`, `22.1.1` → `22`) | the pkg filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
