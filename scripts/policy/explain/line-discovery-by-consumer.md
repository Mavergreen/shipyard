# line-discovery-by-consumer

State: implemented for the tracked Go release watcher and its notification
manager declarations.

Contract: Do not add watch files or notification-only PRs for new upstream lines. A capped consumer Renovate build signals the need for a new line, then consumers migrate when their own bump requires it.

`shipyard-check --root .` checks the tracked Go line's Renovate configuration
for the retired notification-only manager and detects the original
`NEXT-LINE-WATCH` file. It also recognizes the retired manager if the path and
dependency name have changed while it still captures the same `LATEST_GO`
watch value. This preserves the retirement recorded in the Go line's
`79efbbab` commit. The conventions recorded the removal on 2026-09-22.
Maintainers review a failed consumer build when deciding
whether to create and adopt a new upstream line.

The ordinary local and reusable CI gate checks the tracked watcher and
notification manager for release checkouts whose GitHub origin is
`Mavergreen/golang-<digits>`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:7 (954–958)

Binding: Finding:  NEW line-discovery-by-consumer: do not use watch file or notification-only PR; capped consumer Renovate build failure signals need for next line.

> **How a new line gets noticed:** not by a watch file or a notification-only PR — golang tried one
> and dropped it (2026-09-22). A capped repo structurally can't see past its own cap, so the signal
> is a *consumer's* routine Renovate PR failing its build because it needs the next line (a tailscale
> bump that needs Go 1.27, say). Across the ecosystem, that failure is signal enough to decide whether
> a new line repo is warranted.

See `tests/policy-line-discovery-test.sh` for the retired file, manager and
ordinary pinned Go line fixtures.
