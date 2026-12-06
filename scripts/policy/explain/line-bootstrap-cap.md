# line-bootstrap-cap

State: implemented for tracked Go line releases using the setup-go bootstrap.

The checkout check derives the next-line bound from the root UPSTREAM_VERSION
using the same reader as the line scaffold. It binds the root Go Renovate
manager, the separate bootstrap dependency named `go`, and the actual release
workflow setup-go input. Both package rules must set the derived bound and the
selected compiler must remain below it. Ambiguous match conditions or compiler
inputs block the check.

The ordinary local and reusable CI gate runs this check for release
checkouts whose GitHub origin is `Mavergreen/golang-<digits>`.

Contract: When a product has a bootstrap-version cap, set it for the new line alongside the next-line Renovate cap.

Intended home: `scripts/check-family-conventions.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:12 (966–966)

Binding: Finding:  NEW line-bootstrap-cap: set bootstrap cap where product has one.

> 4. Set the bootstrap cap, where the product has one.

Run `shipyard-check --root .` to check the tracked line inputs.
