# progress-observable

State: implemented by the shared verified fetch operation. The portable Bats
fixture verifies disabled and nonterminal progress, retries and unchanged
stdout. In a terminal the same operation selects curl's progress bar.

Existing or intended home: `scripts/mavericks_fetch.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:42 (266–273)

Binding: Finding: progress-observable: enabled only =1, stderr stages, terminal bar versus line-only nonterminal, stdout untouched, retry diagnostics always; interactive fetch clients enable, build scripts do not.

> **`MAVERGREEN_PROGRESS=1` makes the fetch scripts report progress.** Set it and `mavericks_fetch.sh`
> (and so `fetch_sdk.sh`, `fetch_pinned_source.sh`, `fetch_sparkle_framework.sh`) say what they are
> doing on stderr: downloading, verifying and unpacking. At a terminal the download shows curl's progress
> bar; anywhere else, whole lines only, never a carriage return. Unset, or any value but `1`, output is
> exactly what it was, so CI logs and every existing consumer see no change. Stdout is untouched. A
> retried download says so on stderr whatever the setting: one `shipyard_curl:` line per retry, and one
> when it gives up. A product that drives a fetch for a person at a terminal (Longboat) sets it; a build
> script does not.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
