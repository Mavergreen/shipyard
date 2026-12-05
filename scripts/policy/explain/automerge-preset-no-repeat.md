# automerge-preset-no-repeat

State: implemented in the checkout tier.

The native JSON reader verifies the tracked canonical Renovate configuration. A boolean `ignoreTests: false` repeats the shared preset and fails the check. The different value `true` remains legal under this rule. Missing reader evidence or invalid JSON blocks the check. The legacy family gate calls the same predicate even when a checkout lacks release.yml. Its numbered conventions fixture measures a committed canonical config with release.yaml, without a release workflow, and with the ordinary release.yml. It covers the explicit true override, malformed JSON, and missing or linked tracked inputs on the no-release path. The numbered rule 4 wording about other preset keys still requires separate coverage.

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
