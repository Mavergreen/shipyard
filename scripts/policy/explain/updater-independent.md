# updater-independent

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/build_updater.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:3 (2143–2144)

Binding: Finding: updater-independent/signing-no-key-exposure: every product updater must not link product updated, verify loads; EdDSA secret org key signs.

> - Every product ships a Sparkle updater `.app` that **must not link the product it updates** (self-update
>   circularity — assert with `otool -L`). EdDSA-signed; private key is the `SPARKLE_PRIVATE_KEY` secret.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
