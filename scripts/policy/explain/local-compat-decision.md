# local-compat-decision

State: implemented structural decision validation in the checkout slice. Semantic judgment and live task verification remain separate.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

Contract: Require digest-bound classification, reason, revisit condition and existing evidence for each discovered patch or declared compatibility file. Temporary rows require destination and stable exit-task shape. Technical merit and live task existence are separate proof obligations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:4 (18–24)

Binding: Route fixes to their shared/upstream home, not sideways; scope local debt to the shared fix that retires it; record family-actionable work where the family will act.

> **Each product leaves Mavericks easier to target than it found it.** Mavergreen is not only making
> things for Mavericks; it is making it systematically, incrementally and persistently easier to make
> things for Mavericks. A fix a product needed goes *up* into a shared home — shipyard, Recaulk, the
> toolchains, or upstream itself — never *sideways* into the next repo. A per-repo workaround is debt:
> declare it as a deviation whose reason names the shared fix that would retire it. When work hits
> something hard, record it where the family will act on it (shipyard's queue, or a spec), not only in
> the product's own notes.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:9 (561–563)

Binding: Finding:  local-compat-decision/shared-fix-ownership: per-repo backfill last resort genuinely local, recorded baked input in INGREDIENTS, delete when Recaulk gains symbol.

> 3. **Per-repo** -- a last resort, only for a genuinely repo-specific quirk (a header one product's build
>    alone needs), recorded in that repo's `INGREDIENTS.md` as a baked-in input. Delete it when Recaulk
>    gains the symbol.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
