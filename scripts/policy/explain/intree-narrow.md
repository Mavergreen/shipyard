# intree-narrow

State: implemented in the shared post-build assertion.

Every exemption names a literal path and gives a reason. A trailing slash
extends that exemption to the subtree. A bare path still matches exactly and
warns when it names an existing directory.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:82 (3625–3625)

Binding: Finding:  intree-narrow: one entry per line; reason after # comment.

> - One entry per line. Everything after `#` is a comment; the reason for the entry belongs there.

### family-conventions-checked-not-just-written-down:84 (3628–3629)

Binding: Finding:  intree-narrow: trailing slash entry permits whole matching subtree.

> - An entry ending in `/` is a **prefix** match. `dist/` exempts the entire subtree beneath it, and
>   nothing written anywhere under it is ever reported.

### family-conventions-checked-not-just-written-down:85 (3630–3633)

Binding: Finding:  intree-narrow: no trailing slash exact single path, existing directory without slash warns and does not permit contents.

> - An entry without the trailing slash is an **exact** match on a single path. `dist` allows a file
>   literally named `dist` and matches nothing inside a directory of that name — so a directory
>   written without its slash allows nothing at all. The script warns when an entry names a directory
>   that exists on disk, for exactly this reason.

### family-conventions-checked-not-just-written-down:86 (3634–3634)

Binding: Finding:  intree-narrow: absent allowlist permits nothing.

> - A repo with no such file allows nothing, which is the right default.

### family-conventions-checked-not-just-written-down:87 (3636–3641)

Binding: Finding:  intree-narrow: choose narrowest effective allowlist; subtree exemptions hide all later writes, including packaging outputs.

> **Prefer the narrowest entry that works**, and know what a subtree entry costs. shipyard and clang
> both declare `dist/` and both run the bare assertion at the *end* of the build job: packaging,
> signing and appcast therefore all run inside the exempt subtree, and nothing they
> write there is checked. That is a deliberate trade — asserting last covers more of the job than
> asserting before the first `mkdir` does — but it is a trade, not a freebie. A maintainer who
> declares `build/` "for one file" has handed every later change a repo-wide exemption.
