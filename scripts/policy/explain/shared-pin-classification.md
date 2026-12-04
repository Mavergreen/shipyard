# shared-pin-classification

State: implemented in the native ingredient selector. It binds push paths and the exact reusable call inputs, using the same glob language as trigger checks. Release notes and the runtime repackage decision share the own-upstream selector grammar.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:36 (1795–1811)

Binding: Finding: shared-pin-classification/notes-footer-spacing: shared own-upstream path:KEY decision across trigger and notes, content-aware KEY=VALUE detection not filename/naive base64 padding, footer separator only when needed; historical defects motivate one shared decision.

> - **Three generator defects surfaced by this migration's family sweep, fixed before any product push**
>   (`f54a0cd`, `a566a06`, `26d6139`): `ingredient-notes.sh` dispatched per-key vs. opaque-blob rendering
>   by filename extension (`*.sh`), so a `KEY=VALUE` pin file under any other name (swift-toolchain's
>   `pins.env`) fell into the byte-delta fallback and reported a rewritten DERIVED expression as an
>   ingredient move that never happened; `ingredient-pins.sh` understood only a whole-path
>   `own-upstream-paths` entry, so `repackage-decision.sh`'s `path:KEY` form (`pins.env:SWIFT_VERSION`)
>   was silently ignored there, leaving the repackage trigger and the release notes free to disagree on
>   the swift repos' own-upstream bump; and the footer's `---` rule printed even with nothing after it.
>   Switching the first defect's dispatch from extension to content (does this file contain a
>   `KEY=VALUE` line?) then needed two more review rounds to hold: an uppercase-only key class still
>   matched a base64 CA-bundle padding line (`MK9=`) as a one-line "assignment", which would have
>   published base64 fragments as a build ingredient on golang's next CA-bundle refresh had the first
>   round shipped alone — caught before it ever reached a real release. **The shape worth remembering:
>   two scripts were answering the same question differently** — `repackage-decision.sh` decides
>   whether a pin is the repo's own upstream, and `ingredient-pins.sh` had to re-derive that same answer
>   from the same YAML and, until this fix, got it wrong. A future split of "decide X" from "act on X
>   already decided" needs one shared decision, never two independent parses of the same input.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
