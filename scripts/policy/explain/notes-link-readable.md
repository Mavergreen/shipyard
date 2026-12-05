# notes-link-readable

State: implemented for the reviewed Swift tagged changelog and Ed25519 pinned history recipes.

Entry point: `scripts/upstream-notes.sh --verify-link --root ROOT --out REPORT`. Tier: operation.

The reviewed Swift recipe binds the exported release-tag format to
`pins.env` and the tracked derivation reader. It verifies the public
link and requires readable changelog text at both the tag and the
tracked commit. It compares those exact bytes. The reviewed Ed25519
recipe binds the public history URL to tracked `UPSTREAM_COMMIT` and
requires the matching upstream commit with a readable message.
Only the fixed public HTTPS destinations for these recipes are queried.
Unavailable provider evidence or changed recipes produce blocked
findings. A missing destination or conflicting content produces a failed
finding. The historical Tailscale fixture is verified separately by
`hook-fixture-tested`.

- [Swift's tagged release changelog](https://github.com/swiftlang/swift/blob/swift-6.4.2-RELEASE/CHANGELOG.md)
- [Ed25519 pinned upstream history](https://github.com/orlp/ed25519/commits/b1f19fab4aebe607805620d25a5e42566ce46a0e)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-new-upstream-links-upstream-s-own-notes:7 (1967–1968)

Binding: Finding: notes-link-readable: encode tag shape in format string and verify current version URL and anchor exist before commit.

>   Put the tag shape in the format string (`releases/tag/llvmorg-%s`, `releases/tag/v%s`). Check that
>   the URL — and its `#anchor`, if it has one — really exists for the current pin before committing it.

### a-new-upstream-links-upstream-s-own-notes:8 (1969–1973)

Binding: Finding: notes-link-readable: link actual readable release notes, changelog at tag or pinned commit history if no releases; empty release page insufficient.

> - **Link what a reader can actually read.** A GitHub release page with an empty body is a link to
>   nothing: Swift publishes no notes for patch releases, so the swift repos link `CHANGELOG.md` at the
>   release tag instead. An upstream with no releases at all links the pinned commit's history
>   (ed25519: `commits/<UPSTREAM_COMMIT>` — the hook may read the repo's own pin, since a commit date
>   cannot be mapped back to a commit).

### a-new-upstream-links-upstream-s-own-notes:10 (1981–1986)

Binding: Finding: hook-fixture-tested/portable-shell: dynamic hook 10.9-safe sh, test real-page fixture not network; when exact entry absent or network down provide less specific working URL and stderr reason; reconcile with broken-hook fatal rule.

> - **A script, not a URL template, because some upstreams cannot be addressed by version.** Tailscale's
>   changelog is anchored by *date* (`#2026-08-19-client`), so its hook fetches the page, finds the
>   client entry titled exactly `Tailscale v<version>`, and links that anchor. A hook like that: stays
>   10.9-safe sh (BWK awk — it runs wherever notes are generated); is tested against a **fixture** of the
>   real page, not the network; and when it cannot find the specific entry (no entry for that release,
>   page unreachable) prints a less specific but working URL and says why on stderr.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
