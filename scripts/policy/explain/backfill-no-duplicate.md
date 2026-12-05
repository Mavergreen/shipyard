# backfill-no-duplicate

State: implemented by `scripts/policy/check-backfill-symbols.sh`.

Pass the separate MacPorts and family static archives before combining them.
The operation checks exact external definitions within each Mach-O
architecture and reports duplicates with the architecture and symbol. It
returns 2 when either archive cannot be measured completely. Undefined
references do not count as definitions.

The fixture builds real Mach-O archives. It checks x86_64 and arm64 on
Linux and x86_64 and i386 with the native Mavericks compiler.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:7 (557–558)

Binding: Finding:  backfill-no-duplicate: MacPorts and family source must never define same symbol; delete family copy when upstream gains it.

>    - **Rule 2:** MacPorts and our code never define the same symbol (the link fails). When MacPorts gains
>      a symbol we carry, ours is deleted.

See `tests/policy-backfill-symbols-test.sh` for the operation fixtures.
