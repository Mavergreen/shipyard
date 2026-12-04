# helper-check-drift

State: implemented by the installed `mavergreen check` command. It reports
manifest and farm inconsistencies on standard error, including a symlink
whose target has the correct owner but names a different export. Native
macOS checks also read recorded system replacements for drift.

Contract: The helper check command detects dangling/unowned farm links, product-directory mismatch, missing links and system-replacement drift, reports on stderr and exits nonzero; installed-shipyard assertions invoke it.

Implementation: `scripts/mavergreen.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-helper-mavergreen:9 (2974–2974)

Binding: Finding:  NEW helper-check-drift: check detects dangling or unowned farm links, product-directory mismatch, missing links and system-replace drift, reports stderr and nonzero; assert-installed-shipyard invokes it.

> | `check` | dangling farm links, links into a directory with no manifest, a manifest whose `product` is not its directory, missing links, system-replace drift — each on stderr, non-zero on any. scripts/assert-installed-shipyard.sh runs it |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
