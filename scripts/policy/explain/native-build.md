# native-build

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-shell-portability.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-build-must-also-run-natively-on-10-9:2 (361–364)

Binding: Finding:  native-build: generally support real 10.9 native product builds with deliberate exceptions; CI modern-host only does not prohibit native developer builds.

> CI and day-to-day development happen on modern macOS, but a Mavergreen product's build must
> generally still work **natively on a real Mavericks box**, with occasional deliberate exceptions. That
> is not sentiment: a 10.9 build is the check that a Linux or modern-Mac build's inputs and assumptions are honest,
> and it is how the family avoids depending on a runner it can never reproduce.

### the-build-must-also-run-natively-on-10-9:8 (383–383)

Binding: Finding:  native-build: prefer plain shell over Homebrew dependency for native execution; preference rather than absolute prohibition.

> - Otherwise prefer plain shell over anything that arrived with Homebrew.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
