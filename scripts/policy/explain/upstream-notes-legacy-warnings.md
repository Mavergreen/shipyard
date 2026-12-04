# upstream-notes-legacy-warnings

State: implemented. Standalone generation warns and produces no section when data is unavailable. The strict path provides distinct exit statuses to stop the release where appropriate.

Contract: Only the legacy standalone section-output mode suppresses missing/broken hooks into warnings and no section. Current --url-only release-generator mode fails closed when a due link is missing or broken, except an explicit no-upstream-notes reason.

Intended home: `scripts/upstream-notes.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-new-upstream-links-upstream-s-own-notes:3 (1947–1954)

Binding: Finding: upstream-notes-due/notes-fail-closed: hook via --url-only returns 3 repackage benign, 4 missing excusable only with reason, 5 broken fatal; determine due before looking for hook; older standalone mode still available.

> - **Shipyard turns it into a `### What changed` bullet; the repo only answers "where".**
>   `release-notes.sh` calls this hook through `upstream-notes.sh --url-only`, whose exit code says
>   whether a missing link is due (3 = a repackage), absent (4 = no hook) or broken (5 = tags unknowable
>   or the hook itself failed) — it decides whether a link is DUE before it even looks for the hook, so
>   a repackage never needs one to exist. Only 3 is benign; the generator turns 4 with no declared
>   reason, and 5, into a stopped release. A repo not yet calling the generator can still get the older
>   standalone `### Upstream` section by calling `sh "$SHIPYARD_SCRIPTS/upstream-notes.sh" "$VER"`
>   (no `--url-only`) and appending what it prints (tailscale's `release.yml`).

### a-new-upstream-links-upstream-s-own-notes:4 (1955–1959)

Binding: Finding: upstream-notes-due/history-complete: new upstream only based on other same-upstream tags; repackage none. RULING standalone upstream-notes mode warns on unavailable tags, whereas current generator --url-only treats inability to decide as fatal; preserve mode scope. Adjudication: Tag-list uncertainty warns only in legacy standalone section mode and blocks the current generator mode; no false new-upstream claim in either mode.

> - **Only for a NEW upstream.** `upstream-notes.sh` links when no *other* `<upstream>-mavericks.*` tag
>   exists, so a repackage gets nothing. It decides from the tags rather than the previous release,
>   because with parallel lines the previous release can be another line's. A shallow clone or a repo
>   whose tags it cannot list gets no section and a warning — never a false "new" — so the notes job
>   needs `fetch-depth: 0`.

### a-new-upstream-links-upstream-s-own-notes:11 (1987–1988)

Binding: Finding: RULING standalone upstream-notes mode warns on hook absence/failure/invalid URL; current generator --url-only fails closed for due but missing or broken links except a declared reason. Preserve mode scope. Adjudication: Never-fail applies to legacy standalone output only; --url-only/current-generator failures retain strict due-link semantics.

> - **Never fails a release.** No hook, a failing hook, or output that is not exactly one `http(s)` URL
>   → no section, a warning on stderr. Notes are prose.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
