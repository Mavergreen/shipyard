# notes-link-readable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/upstream-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-new-upstream-links-upstream-s-own-notes:7 (1952–1953)

Binding: Finding: notes-link-readable: encode tag shape in format string and verify current version URL and anchor exist before commit.

>   Put the tag shape in the format string (`releases/tag/llvmorg-%s`, `releases/tag/v%s`). Check that
>   the URL — and its `#anchor`, if it has one — really exists for the current pin before committing it.

### a-new-upstream-links-upstream-s-own-notes:8 (1954–1958)

Binding: Finding: notes-link-readable: link actual readable release notes, changelog at tag or pinned commit history if no releases; empty release page insufficient.

> - **Link what a reader can actually read.** A GitHub release page with an empty body is a link to
>   nothing: Swift publishes no notes for patch releases, so the swift repos link `CHANGELOG.md` at the
>   release tag instead. An upstream with no releases at all links the pinned commit's history
>   (ed25519: `commits/<UPSTREAM_COMMIT>` — the hook may read the repo's own pin, since a commit date
>   cannot be mapped back to a commit).

### a-new-upstream-links-upstream-s-own-notes:10 (1966–1971)

Binding: Finding: hook-fixture-tested/portable-shell: dynamic hook 10.9-safe sh, test real-page fixture not network; when exact entry absent or network down provide less specific working URL and stderr reason; reconcile with broken-hook fatal rule.

> - **A script, not a URL template, because some upstreams cannot be addressed by version.** Tailscale's
>   changelog is anchored by *date* (`#2026-08-19-client`), so its hook fetches the page, finds the
>   client entry titled exactly `Tailscale v<version>`, and links that anchor. A hook like that: stays
>   10.9-safe sh (BWK awk — it runs wherever notes are generated); is tested against a **fixture** of the
>   real page, not the network; and when it cannot find the specific entry (no entry for that release,
>   page unreachable) prints a less specific but working URL and says why on stderr.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
