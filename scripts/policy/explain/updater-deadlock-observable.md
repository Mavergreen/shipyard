# updater-deadlock-observable

State: implemented for portable review of retained Sparkle installer
receipt and process observations.

Implementation: `scripts/policy/updater-stall-review.sh`. Tier: operation.

Pass `PRODUCT EXPECTED_VERSION RECEIPT_PLIST SAMPLES`. The receipt is the
retained `pkgutil --pkg-info-plist` result for the registered package on
the boot volume. The sample stream starts with
`schema<TAB>shipyard-updater-stall-samples/v1`, has exactly two chronological
`sample` rows, and ends with `end<TAB>2`. Each row carries the observed
epoch seconds, installer PID and process-instance SHA-256, Autoupdate PID
and process-instance SHA-256, registered updater app path, observed installer
state, and matching receipt SHA-256.

The caller supplies trusted measurements. The two installer states are
`verbose-installer-progressing` and
`verbose-installer-socket-write-blocked`. A positive observation requires a
current receipt and two socket-write blocks for the same process instances.
The review identifies the involved processes and emits no execution
authority. A future Engine must supply separate installer-output drainage
evidence during its rollout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:2 (2150–2157)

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
