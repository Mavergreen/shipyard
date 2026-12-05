# shared-fix-ownership

State: implemented for the pinned MacPorts ingredient before compilation.
The broader ownership decision remains a review of the proposed change.

Run `sh scripts/verify-fetched-source.sh unmodified-macports-ingredient --root
RECAULK --archive MACPORTS_ARCHIVE --tree PREPARED_SOURCE`. This read-only
operation freezes the tracked `components/macports-legacy-support/version`,
requires the official MacPorts upstream, verifies the pinned archive and
compares the complete prepared source before compilation. A changed source
tree fails. Unavailable source, an unsupported pin or another upstream blocks.
A family backfill outside the prepared ingredient is outside the comparison.
Choosing which upstream or family repository should own a new fix, offering
it upstream and recording genuinely local debt remain reviewed decisions.

Local verifier: `scripts/verify-fetched-source.sh`. Tier: decision. The source
contexts also retain the broader ownership review.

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

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:2 (536–539)

Binding: The explicit pre-build verifier proves the official upstream pin,
verified archive and exact consumed tree. Report location is
`components/macports-legacy-support/version`. Choosing where new family
code belongs remains reviewed.

> When a build needs a 10.9-missing symbol or header that neither the 10.9 SDK **nor**
> `macports-legacy-support` provides, someone has to hand-author the back-fill. MacPorts is an unmodified,
> commit-pinned ingredient of Recaulk, and that is what keeps its bumps clean: our code lives beside it,
> never inside it.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:3 (541–544)

Binding: Finding:  required-symbol-purpose/shared-fix-ownership: upstream MacPorts clock_gettime differs from family-authored backfill; three-tier policy contextual to :4–:9.

> **The golang `REQUIRE_DEFINED='_clock_gettime'` pattern is NOT a precedent for putting our code in
> MacPorts.** `clock_gettime` is defined by the **real upstream** macports-legacy-support, which genuinely
> carries it -- golang just *links* it (now through Recaulk). Our *own* back-fill is a different thing
> (upstream doesn't have it) and needs a different home. Three tiers, in order:

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:4 (546–549)

Binding: Finding:  backfill-forwarding/shared-fix-ownership: first offer generally useful C symbol backfill upstream MacPorts; accepted fix propagates via Recaulk ingredient bump.

> 1. **Offer it to the real upstream** -- `github.com/macports/macports-legacy-support` (the MacPorts
>    project). This is the only true "upstreaming"; if accepted it reaches the whole family through the
>    normal Recaulk ingredient bump, zero family maintenance. Best for a genuinely-general C
>    symbol back-fill.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:5 (550–554)

Binding: Finding:  shared-fix-ownership: Recaulk is default family home for own backfills, not mavericks-compat; backfills in librecaulk.a, overrides only libRecaulkSystem.dylib; self-upstream versioning. Follow :6/:7 distinct tests.

> 2. **Recaulk** (`Mavergreen/recaulk`, `src/backfills/` or `src/overrides/`) -- the family's home for its
>    **own** 10.9 back-fills, replacing `mavericks-compat`; a **self-upstream** product (`YYYYMMDD.N`, no
>    `-mavericks`). The **default** home for anything ours that isn't yet, or won't be, upstream.
>    Back-fills go into `librecaulk.a`, which every family product links plainly; overrides go only into
>    `libRecaulkSystem.dylib`. Two rules, each enforced by a Recaulk test:

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:9 (567–569)

Binding: Finding:  local-compat-decision/shared-fix-ownership: per-repo backfill last resort genuinely local, recorded baked input in INGREDIENTS, delete when Recaulk gains symbol.

> 3. **Per-repo** -- a last resort, only for a genuinely repo-specific quirk (a header one product's build
>    alone needs), recorded in that repo's `INGREDIENTS.md` as a baked-in input. Delete it when Recaulk
>    gains the symbol.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:10 (571–573)

Binding: Finding:  shared-fix-ownership: no private generic backfill and no runtime backfill symbol in shipyard (build-only facilities).

> **Do NOT** hand-carry a generically-useful back-fill as a private `.c`/header per repo, and **do NOT**
> put a linked runtime symbol in `shipyard` (it holds build facilities -- CMake fns + scripts -- not
> runtime back-fills).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
