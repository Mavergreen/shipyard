# sdk-fetch-only

State: implemented. The shared fetch selects an explicit version from the
checksum-pinned SDK catalogue. The per-slice SDK rule takes its accepted
version from the architecture's build pin, which admits only the 10.9
and 11.3 build SDKs. A fetchable SDK such as 26.1 remains available by
version without becoming a permitted build target.

Implementation: `scripts/fetch_sdk.sh` and `scripts/sdk-pins.sh`.
Tier: SDK fetch operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:27 (232–232)

Binding: Fetch the integrity-checked pinned 10.9 SDK via the shared SDK facility.

> | `mavericks_fetch_sdk` · `fetch_sdk.sh` | the pinned, integrity-checked MacOSX10.9 SDK | fetching an SDK yourself |

### sdk-pinning-checked-on-what-ships:8 (2363–2368)

Binding: Every enumerated SDK except10.9/11.3 is fetch-only, never a build target. Preserve common verified cache/pin enumeration and checksum-source evidence; revisit need for another build target.

> **Fetch-only SDKs** are pinned by version beside the build targets: `shipyard_sdk_versions` lists every
> fetchable SDK, `shipyard_sdk_pin_version <ver>` gives its pin, and `fetch_sdk.sh --version <ver>` fetches it with
> the same cache and checksum check. A fetch-only SDK (every listed version but 10.9 and 11.3, for Longboat
> to offer) is no arch's build target, so `shipyard_sdk_rule` never accepts it. Each pin records where its sha256 came from: the mirror's published
> digest, or a cross-check against a second mirror when the first publishes none.
> Revisit trigger: a family product needs a fetch-only SDK as a build target.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
