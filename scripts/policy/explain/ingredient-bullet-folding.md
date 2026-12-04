# ingredient-bullet-folding

State: implemented in the native ingredient renderer. A linked move carries its accompanying unowned moves in the same file. An independently owned move keeps its own explanation.

Existing or intended home: `scripts/ingredient-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:42 (1847–1854)

Binding: Finding: ingredient-bullet-folding: in same file linked moved/added key absorbs moved/added unowned keys, independently owned keys keep bullets; if no linked key nothing folds, digest-only change stays own compare.

>   **One bump, one bullet:** in one pin file, when a key with a link moved or was added, every other
>   key of that file that moved or was added and has no owning manager of its own is part of that bump
>   — a `DIGEST` with its `REF`, python-315 sqlite's `SHA256` and `YEAR` with its `VERSION`, swift's
>   `*_SHA` and `*_TARBALL_SHA256` with their release keys, a new component file's `REPO` and `DIGEST`
>   with its `REF`, a `TARBALL_SHA256` added beside a moved `REF` — and gets no bullet. A key with its
>   own manager keeps its own bullet and link rule (boot2docker's `BASE`, which the docker manager owns,
>   still needs `unlinked:`). When no key in the file is linked, nothing folds: a `DIGEST` moving alone
>   is upstream re-tagging the same ref, and it links this repo's compare view like any unowned KEY.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
