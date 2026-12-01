# intree-narrow

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:82 (3593–3593)

Binding: Finding:  intree-narrow: one entry per line; reason after # comment.

> - One entry per line. Everything after `#` is a comment; the reason for the entry belongs there.

### family-conventions-checked-not-just-written-down:84 (3596–3597)

Binding: Finding:  intree-narrow: trailing slash entry permits whole matching subtree.

> - An entry ending in `/` is a **prefix** match. `dist/` exempts the entire subtree beneath it, and
>   nothing written anywhere under it is ever reported.

### family-conventions-checked-not-just-written-down:85 (3598–3601)

Binding: Finding:  intree-narrow: no trailing slash exact single path, existing directory without slash warns and does not permit contents.

> - An entry without the trailing slash is an **exact** match on a single path. `dist` allows a file
>   literally named `dist` and matches nothing inside a directory of that name — so a directory
>   written without its slash allows nothing at all. The script warns when an entry names a directory
>   that exists on disk, for exactly this reason.

### family-conventions-checked-not-just-written-down:86 (3602–3602)

Binding: Finding:  intree-narrow: absent allowlist permits nothing.

> - A repo with no such file allows nothing, which is the right default.

### family-conventions-checked-not-just-written-down:87 (3604–3609)

Binding: Finding:  intree-narrow: choose narrowest effective allowlist; subtree exemptions hide all later writes, including packaging outputs.

> **Prefer the narrowest entry that works**, and know what a subtree entry costs. shipyard and clang
> both declare `dist/` and both run the bare assertion at the *end* of the build job: packaging,
> signing and appcast therefore all run inside the exempt subtree, and nothing they
> write there is checked. That is a deliberate trade — asserting last covers more of the job than
> asserting before the first `mkdir` does — but it is a trade, not a freebie. A maintainer who
> declares `build/` "for one file" has handed every later change a repo-wide exemption.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
