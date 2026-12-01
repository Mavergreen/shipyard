# host-guard-explicit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-host-tools.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-build-must-also-run-natively-on-10-9:9 (385–387)

Binding: Finding:  host-guard-explicit: mark CI-only modern-tool scripts; portable-shell/no-python-native apply to scripts shared with native 10.9. CI-only scope permits modern tools.

> Scripts that only ever run **in CI** (the conventions gate, release-notes generation, the publish path)
> may use `python3`, `sort -V`, and modern tools freely — but say so, so the next person knows which side
> of the line a script is on. When a script must work in both places, the 10.9 constraint wins.

### family-conventions-checked-not-just-written-down:70 (3544–3546)

Binding: Finding:  host-guard-explicit: one guarded macOS-only call marker directly above applies only next line with named guard.

> - **A guarded call** in a host-agnostic file carries `# platform: guarded macOS-only call -- <the
>   guard>` on the line directly above it. The comment covers that one line only: not the next one, and
>   not across a blank line.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
