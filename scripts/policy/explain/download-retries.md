# download-retries

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavericks_fetch.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:35 (235–235)

Binding: Shared curl retries reset/stall/429/5xx from scratch up to configured/default5; 404 fails immediately, file/stdout publish only on success, and 10.9 curl compatibility is retained.

> | `shipyard_curl URL OUT\|-` · `mavericks_fetch.sh` | one download, retried from scratch on a reset, a stall, HTTP 429 or 5xx (up to `SHIPYARD_FETCH_TRIES`, default 5); a 404 fails at once; `OUT` appears only complete, and `-` prints the body only after the attempt that succeeded; runs on 10.9's curl 7.30 | a bare `curl`, or `curl --retry` (it does not retry a connection reset) |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
