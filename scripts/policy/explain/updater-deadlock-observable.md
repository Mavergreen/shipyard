# updater-deadlock-observable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/build_updater.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:2 (2135–2142)

Binding: Finding: updater-deadlock-observable: if installed receipt is new but updater stalls due unread installer output, quit Autoupdate; replacement Engine must drain output; existing Sparkle not fixed before retirement.

> - **An update of a large pkg can sit forever after it has installed** (Sparkle 1.27.3, measured
>   2026-10-18 updating clang22-cross on Golden Gate). The privileged helper runs
>   `installer -verboseR`, whose output goes to an 8 KB socket nothing reads, so a long install's
>   output fills it and installer blocks on its last write. Check the receipt
>   (`pkgutil --pkg-info <identifier>`); if it shows the new version, quit the updater's Autoupdate
>   process (no sudo needed), and installer exits at once. No fix is coming to the Sparkle updaters,
>   since the flag day retires them; the Engine that replaces them must never leave installer's
>   output unread.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
