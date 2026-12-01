# historical-rebuild-pin

State: planned; no executable enforcement is claimed.

Contract: Rebuild a historical tag with the shipyard version it was built with rather than the newest, preserving removed helper compatibility.

Intended home: `scripts/lifecycle-preflight.sh`.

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
