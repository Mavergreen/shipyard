# nonshipping-no-publish

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:11 (807–812)

Binding: Finding:  nonshipping-no-publish: top-level markdown/tests/notes/deviation exclusions mean no publish or major tag, still build/test; .github ships; retain delayed tests-only-fix revisit.

> - **A push that ships nothing does not publish.** When everything changed since the last release tag is
>   top-level `*.md`, `tests/**`, `release-notes/**` or a `- self-upstream-exclude:<glob>` path,
>   `check-release-version.sh --shipping` prints `no`: `version-check` passes `--publishing no` and skips
>   publish (shipyard: and the major tag), while build and tests still run as feedback. The next shipping
>   push releases it. `.github/` ships: a workflow is packaging, and shipyard's are consumed at `@v1`.
>   Revisit if a tests-only fix to shipped behaviour waits too long for its release.

### a-release-is-a-declared-state-not-an-event:8 (1468–1471)

Binding: Finding: declared-state: shipyard counter product explicitly exempt from adoption; its no-section exception is not general precedent. RULING shipyard declared-state exception does not waive nonshipping change filter. Adjudication: Shipyard is exempt from declared-state adoption, not from its separately specified nonshipping-change publication filter.

> - **shipyard itself does not adopt this.** Its version is `v<line>.N` (scheme `counter`), so its
>   own state changes on every push, and every push already publishes by design (see "Release
>   workflow" above and shipyard's own `INGREDIENTS.md`). That is shipyard's declared exception, not a
>   pattern to copy — shipyard has no `## Declared state` section of its own.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
