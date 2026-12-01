# ingredients-present

State: implemented in the portable checkout slice. Existing gates remain active.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Contract: In declared product context require an INGREDIENTS.md file. Content, tracking and ingredient semantics are separate contracts.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### consuming-a-mavergreen-toolchain-auto-propagation:10 (2044–2050)

Binding: Finding: ingredients-present/ingredient-tracked: record every baked input, pin, Renovate status and bump effect; track every trackable input, explain untrackable and compensating reproducibility controls, never fragile tracker just to fill cell.

> - **Track every trackable ingredient; document the ones you can't.** An ingredient with neither a
>   Renovate customManager nor a written reason is a silent staleness hole — the product ships built from
>   an input nobody is watching. Give each repo an `INGREDIENTS.md`: every input baked into the artifact,
>   where it's pinned, its Renovate status, and what a bump does. Where no clean datasource exists (a
>   rolling URL with no version, a moving `@v1` tag), say so and say what compensates — vendoring plus a
>   hash pin keeps builds reproducible even when nothing is watching upstream. Don't invent a fragile
>   tracker (scraping a download page for a date) just to fill a cell.

### family-conventions-checked-not-just-written-down:9 (3362–3362)

Binding: Finding:  ingredients-present: check3 requires INGREDIENTS.md.

> | **3.** `INGREDIENTS.md` exists | An input nobody documented is an input nobody is watching |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
