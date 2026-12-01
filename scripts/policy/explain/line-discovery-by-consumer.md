# line-discovery-by-consumer

State: planned; no executable enforcement is claimed.

Contract: Do not add watch files or notification-only PRs for new upstream lines. A capped consumer Renovate build signals the need for a new line, then consumers migrate when their own bump requires it.

Intended home: `scripts/policy/workflow/model.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:7 (948–952)

Binding: Finding:  NEW line-discovery-by-consumer: do not use watch file or notification-only PR; capped consumer Renovate build failure signals need for next line.

> **How a new line gets noticed:** not by a watch file or a notification-only PR — golang tried one
> and dropped it (2026-09-22). A capped repo structurally can't see past its own cap, so the signal
> is a *consumer's* routine Renovate PR failing its build because it needs the next line (a tailscale
> bump that needs Go 1.27, say). Across the ecosystem, that failure is signal enough to decide whether
> a new line repo is warranted.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
