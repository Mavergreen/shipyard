# x86-signature-optional

State: implemented. The artifact tier reads the native load commands and records
10.9 x86_64 executable, dylib and bundle slices without an `LC_CODE_SIGNATURE`
under this allowance. ARM slices are outside its scope. Separate signing and
compatibility requirements still apply.

Contract: A 10.9 x86_64 binary does not require codesign. This does not waive the arm64 ad-hoc signature proof or artifact-specific signing requirements.

Intended home: `scripts/check-artifact-conformance.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-rust-product-builds-on-linux:12 (1228–1228)

Binding: Finding: NEW x86-signature-optional: 10.9 x86_64 binary does not require codesign; this does not waive arm64 signature proof.

> | `codesign` | nothing: a 10.9 x86_64 binary needs no signature |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
