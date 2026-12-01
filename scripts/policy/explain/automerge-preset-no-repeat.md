# automerge-preset-no-repeat

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:11 (602–604)

Binding: Finding:  automerge-preset-no-repeat: do not restate preset ignoreTests false; different true exception permitted.

> - **Do not restate `ignoreTests: false` locally** — the preset sets it, and a local copy silently stops
>   tracking the preset the day the preset changes. `check-family-conventions.sh` fails on it. Overriding
>   with a *different* value (`true`, above) stays legal: that is a decision, not a duplicate.

### family-conventions-checked-not-just-written-down:10 (3363–3363)

Binding: Finding:  automerge-preset-no-repeat: check4 disallows locally repeated preset keys.

> | **4.** No Renovate key the shared preset already sets | A local copy silently stops tracking the preset when the preset changes |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
