# hook-fixture-tested

State: implemented for the reviewed Tailscale hook and its committed offline fixtures.

Entry point: `scripts/upstream-notes.sh --verify-fixture --root ROOT --out REPORT`. Tier: operation.

The reviewed Tailscale hook, launcher, product test, and tracked fixture
are frozen by exact digest. The runner replays the product test and checks
an exact November 2026 client anchor against a short excerpt of the
official changelog. The original product fixture also covers a missing
release entry and unavailable fixture. Every curl request in this
operation is confined to local files. Unsupported or changed tracked
inputs produce a blocked finding.

- [Official Tailscale changelog and pinned client entry](https://tailscale.com/changelog#2026-11-02-client)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-new-upstream-links-upstream-s-own-notes:10 (1981–1986)

Binding: Finding: hook-fixture-tested/portable-shell: dynamic hook 10.9-safe sh, test real-page fixture not network; when exact entry absent or network down provide less specific working URL and stderr reason; reconcile with broken-hook fatal rule.

> - **A script, not a URL template, because some upstreams cannot be addressed by version.** Tailscale's
>   changelog is anchored by *date* (`#2026-08-19-client`), so its hook fetches the page, finds the
>   client entry titled exactly `Tailscale v<version>`, and links that anchor. A hook like that: stays
>   10.9-safe sh (BWK awk — it runs wherever notes are generated); is tested against a **fixture** of the
>   real page, not the network; and when it cannot find the specific entry (no entry for that release,
>   page unreachable) prints a less specific but working URL and says why on stderr.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
