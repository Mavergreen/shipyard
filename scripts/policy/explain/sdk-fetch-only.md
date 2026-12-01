# sdk-fetch-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/sdk-pins.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:27 (227–227)

Binding: Fetch the integrity-checked pinned 10.9 SDK via the shared SDK facility.

> | `mavericks_fetch_sdk` · `fetch_sdk.sh` | the pinned, integrity-checked MacOSX10.9 SDK | fetching an SDK yourself |

### sdk-pinning-checked-on-what-ships:8 (2348–2353)

Binding: Finding: sdk-fetch-only: version/pin enumeration and verified cache; fetch-only SDK never arch target, record checksum provenance, revisit need as target.

> **Fetch-only SDKs** are pinned by version beside the build targets: `shipyard_sdk_versions` lists every
> fetchable SDK, `shipyard_sdk_pin_version <ver>` gives its pin, and `fetch_sdk.sh --version <ver>` fetches it with
> the same cache and checksum check. A fetch-only SDK (26.1, for Longboat to offer) is no arch's build target, so
> `shipyard_sdk_rule` never accepts it. Each pin records where its sha256 came from: the mirror's published
> digest, or a cross-check against a second mirror when the first publishes none.
> Revisit trigger: a family product needs a fetch-only SDK as a build target.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
