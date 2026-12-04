# shell-helper-names

State: implemented for tracked authored shell programs in the checkout tier.

Contract: Public shared shell helpers use shipyard_* names, never the removed mav_* aliases.

Runner: `scripts/policy/rules/authored-source.sh`.

The shared command-position lexer checks tracked shell scripts and reports
calls and definitions of the removed shared aliases. See `lexer-supported`
for the lexer’s supported syntax. Dynamic command names and workflow run
blocks require their own workflow analysis. An unrelated product symbol
with the same prefix is allowed.

Evidence: `tests/policy-shell-helper-names-test.sh` exercises the public report
with current calls, old calls, old definitions, comments and quoted examples.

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

Run `shipyard-check --root ROOT` for checkout results.
