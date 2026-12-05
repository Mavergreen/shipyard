# updater-pane-result

State: implemented. The updater uses one native outcome table for the available-version marker, completion date, and exit status. Each delegate supplies an explicit outcome and the table leaves markers alone when no pane key is configured.

Existing or intended home: `MavericksSparkle.cmake`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:17 (2225–2231)

Binding: Finding: updater-pane-result: PANE_HINT_KEY success writes version or removes and CheckedAt, error/abort/watchdog writes neither and exits1; without key no markers and exit0; retire when Engine replaces Sparkle.

> - **Pane-hint mode tells a pane "no update" from "couldn't check".** With `PANE_HINT_KEY <key>`,
>   a found update writes the version to `<key>` and no update removes it; either also writes
>   `<key>CheckedAt`, an `NSDate`, in the same defaults domain (the updater's bundle id). An abort, an
>   error or the watchdog writes neither and exits 1, so a pane reads a stale or missing `<key>CheckedAt`
>   as "couldn't check". `SULastCheckTime` proves nothing: Sparkle 1.27.3 writes it when a check starts.
>   Without `PANE_HINT_KEY` nothing changes: no marker, and every check exits 0. The flag-day Engine's
>   `outdated --plist` supersedes the marker. Revisit: the flag day retires the Sparkle updaters.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
