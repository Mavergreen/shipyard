# shared-fix-ownership

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `mavergreen-project-conventions:3` (lines 14–16): **Core rule: match the family unless the upstream or product genuinely differs — and when you deviate, say so in a comment or PR describing why.** A silent deviation reads as a mistake; a documented one reads as a decision.
- `mavergreen-project-conventions:4` (lines 18–24): **Each product leaves Mavericks easier to target than it found it.** Mavergreen is not only making things for Mavericks; it is making it systematically, incrementally and persistently easier to make things for Mavericks. A fix a product nee
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:1` (lines 528–528): ## Where family-authored 10.9 back-fills live (headers + polyfill symbols)
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:2` (lines 530–533): When a build needs a 10.9-missing symbol or header that neither the 10.9 SDK **nor** `macports-legacy-support` provides, someone has to hand-author the back-fill. MacPorts is an unmodified, commit-pinned ingredient of Recaulk, and that is w
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:3` (lines 535–538): **The golang `REQUIRE_DEFINED='_clock_gettime'` pattern is NOT a precedent for putting our code in MacPorts.** `clock_gettime` is defined by the **real upstream** macports-legacy-support, which genuinely carries it -- golang just *links* it
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:4` (lines 540–543): 1. **Offer it to the real upstream** -- `github.com/macports/macports-legacy-support` (the MacPorts project). This is the only true "upstreaming"; if accepted it reaches the whole family through the normal Recaulk ingredient bump, zero fami
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:5` (lines 544–548): 2. **Recaulk** (`Mavergreen/recaulk`, `src/backfills/` or `src/overrides/`) -- the family's home for its **own** 10.9 back-fills, replacing `mavericks-compat`; a **self-upstream** product (`YYYYMMDD.N`, no `-mavericks`). The **default** hom
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:6` (lines 549–550): - **Rule 1:** `librecaulk.a` defines no symbol the pinned 10.9 SDK's libraries already export; such code belongs in `src/overrides/`.
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:7` (lines 551–552): - **Rule 2:** MacPorts and our code never define the same symbol (the link fails). When MacPorts gains a symbol we carry, ours is deleted.
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:8` (lines 554–560): Every back-fill defers to the system's implementation when the running macOS has one, through a generated forwarding layer, so a back-fill source holds only the 10.9 implementation; header-inline functions and data symbols are not forwarded
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:9` (lines 561–563): 3. **Per-repo** -- a last resort, only for a genuinely repo-specific quirk (a header one product's build alone needs), recorded in that repo's `INGREDIENTS.md` as a baked-in input. Delete it when Recaulk gains the symbol.
- `where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:10` (lines 565–567): **Do NOT** hand-carry a generically-useful back-fill as a private `.c`/header per repo, and **do NOT** put a linked runtime symbol in `shipyard` (it holds build facilities -- CMake fns + scripts -- not runtime back-fills).

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
