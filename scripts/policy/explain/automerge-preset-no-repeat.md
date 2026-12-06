# automerge-preset-no-repeat

State: implemented in the checkout tier.

The native JSON reader verifies the tracked canonical Renovate
configuration. Both checkout gates compare complete direct values
in a config extending `github>Mavergreen/shipyard` against the
trusted `default.json`. This includes booleans, maps and lists.
The duplication gate passes a different value. The automerge
exception rule independently checks the override's scope and reason.
The longstanding `ignoreTests: false` check also applies in a
scoped package rule.

Ordinary Check 4 compares tracked canonical configuration before a
project adds `release.yml`. The separate metadata gate still requires
the canonical schema and shared preset.

Comparison covers the direct settings in Shipyard's shared file.
The schema, preset selection and description fields carry metadata.
A configuration inherited through another preset, and local
values within a changed array or object, need their own evaluation.
Missing reader or preset evidence blocks the check.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:11 (608–610)

Binding: Finding:  automerge-preset-no-repeat: do not restate preset ignoreTests false; different true exception permitted.

> - **Do not restate `ignoreTests: false` locally** — the preset sets it, and a local copy silently stops
>   tracking the preset the day the preset changes. `check-family-conventions.sh` fails on it. Overriding
>   with a *different* value (`true`, above) stays legal: that is a decision, not a duplicate.

### family-conventions-checked-not-just-written-down:10 (3395–3395)

Binding: Finding:  automerge-preset-no-repeat: check4 disallows locally repeated preset keys.

> | **4.** No Renovate key the shared preset already sets | A local copy silently stops tracking the preset when the preset changes |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
