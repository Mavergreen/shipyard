# unlinked-scoped

State: implemented in the deviation parser consumed by the native ingredient renderer. The reason applies to the declared path or key scope, and wildcard-only path scopes are refused.

Existing or intended home: `scripts/ingredient-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:41 (1840–1845)

Binding: Finding: unlinked-scoped: scoped path or path:KEY glob and reason yields no-change-notes; shell glob spans colon, exact path does not cover key; reject unscoped or wildcard-only declaration.

>   4. otherwise a declared reason under `INGREDIENTS.md`'s `## Conformance deviations`:
>      `- unlinked:<pin path>[:KEY]: <reason>`, and the bullet ends `(no change notes: <reason>)`. The
>      scope is a shell glob matched against `<path>` or `<path>:<KEY>`, and `*` spans the colon: an
>      exact path does not cover a KEY in it, but a file glob does (`- unlinked:components/*: …` covers
>      every KEY of every file under `components/`). An unscoped `- unlinked: …` or `- unlinked:*: …`
>      would switch the rule off for the whole repo, so `deviations.sh` refuses it.

### artifact-conformance-checked-at-package-time:21 (2664–2668)

Binding: Finding:  unlinked-scoped: only unlinked pin scope can end uppercase :KEY; other kinds reject KEY, unlinked bare/* refused.

> Beyond the gate and the artifact checker, `ingredient-notes.sh` reads `unlinked:<pin path>[:KEY]`
> ("Release notes", above): a moved pin with no change notes to link. It is the one kind whose scope
> may end in `:KEY` (uppercase, as the pin's assignment spells it), because a release-notes link
> belongs to a pin, the file plus its KEY; `deviations.sh` refuses a `:KEY` on any other kind, where it
> could never match and would excuse nothing in silence, and refuses an `unlinked` with no scope or `*`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
