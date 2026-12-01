# build-mode-values

State: planned; no executable enforcement is claimed.

Contract: The shared mode reports mavericks only on a 10.9.x build host and modern on every other host; consumers do not hand-roll host/architecture detection.

Intended home: `scripts/mavericks_mode.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:26 (226–226)

Binding: Use shared host mode detection with mavericks only on 10.9.x and modern elsewhere.

> | `mavericks_build_mode` · `MavericksMode` · `mavericks_mode.sh` | reports the build host: `mavericks` on a 10.9.x host, `modern` anywhere else | arch/host detection |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
