# recaulk-no-sdk-symbol

State: planned; no executable enforcement is claimed.

Contract: librecaulk.a defines no symbol exported by the pinned10.9 SDK; intentional system overrides live in the separate override library.

Intended home: `scripts/check-artifact-conformance.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:6 (549–550)

Binding: Finding:  NEW recaulk-no-sdk-symbol: librecaulk.a defines no pinned 10.9 SDK-exported symbol; such overrides go src/overrides.

>    - **Rule 1:** `librecaulk.a` defines no symbol the pinned 10.9 SDK's libraries already export; such code
>      belongs in `src/overrides/`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
