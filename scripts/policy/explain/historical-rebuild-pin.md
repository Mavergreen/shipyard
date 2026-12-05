# historical-rebuild-pin

State: implemented for the reviewed historical Swift runtime and
pre-rename Tailscale macOS packaging routes with retained published
archive evidence.

Contract: Rebuild a historical tag with the shipyard version it was built with rather than the newest, preserving removed helper compatibility.

The retained Swift macOS cross-build runtime package and pre-rename
Tailscale package provide a historical packaging version when the
release, tag and artifact digests agree, the tracked packaging recipe
uses the installed base builder's default, and the embedded base
metadata matches the earlier published Shipyard package. The Tailscale
review also verifies the archived legacy fetch helper bytes. Use
`scripts/policy/historical-package-version.sh`. The report identifies
the original packaged Shipyard release and digest and checks the
requested reference against them.

Supply the historical product checkout, exact product tag, a trusted
pinned `STEVEDORE` reader outside the checkout and receipt directory,
and a directory holding `product-release.json`, `product-ref.json`,
`product-SHA256SUMS`, the published Swift runtime or Tailscale pkg,
`shipyard-release.json`, `shipyard-ref.json`, `shipyard-SHA256SUMS`,
and the original published Shipyard pkg. The check reads both
archives and compares their immutable byte digests. It reports
the reviewed runtime or macOS package job as its scope.
Rebuilding other jobs, installing a package and provider authority
require their own evidence and approval.

Runner: `scripts/policy/historical-package-version.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:41 (261–264)

Binding: Finding: NEW shell-helper-names: use shipyard_* rather than removed mav_*; NEW historical-rebuild-pin: rebuild historical tags with their original compatible shipyard, not latest.

> **Shipyard's shell helpers are named `shipyard_*`** (`shipyard_curl`, `shipyard_fetch_verified`,
> `shipyard_sdk_pin`, `shipyard_stop_gui_instance`, ...). The old `mav_*` names are gone (2026-10-15).
> A release tagged before its repo moved to them rebuilds only against a shipyard that still had them:
> rebuild a tag with the shipyard version it was built with, never the newest.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
