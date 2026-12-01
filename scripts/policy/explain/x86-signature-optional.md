# x86-signature-optional

State: planned; no executable enforcement is claimed.

Contract: A 10.9 x86_64 binary does not require codesign. This does not waive the arm64 ad-hoc signature proof or artifact-specific signing requirements.

Intended home: `scripts/check-artifact-conformance.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-rust-product-builds-on-linux:12 (1213–1213)

Binding: Finding: NEW x86-signature-optional: 10.9 x86_64 binary does not require codesign; this does not waive arm64 signature proof.

> | `codesign` | nothing: a 10.9 x86_64 binary needs no signature |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
