# required-symbol-purpose

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert_binary_compatible.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:6 (519–528)

Binding: Finding:  required-symbol-purpose: REQUIRE_DEFINED only when linked shim must define used post-10.9 symbol; leave empty for SDK fallback; normal undefined import denylist remains separate.

>   - **`MAVERICKS_REQUIRE_DEFINED_SYMBOLS` is product-specific — do NOT copy golang's blindly.** The guard
>     already denies the common post-10.9 symbols (`_clock_gettime`, `_os_unfair_lock_*`, `_os_log*`, …) as
>     *undefined imports* by default. `REQUIRE_DEFINED` is the opposite assertion — "this symbol MUST be
>     **defined** in the binary" — and is meant ONLY for a product that deliberately *uses* a post-10.9 API
>     and links a 10.9 backport shim that defines it: golang uses `clock_gettime` and ships
>     macports-legacy-support, so it sets `REQUIRE_DEFINED='_clock_gettime'` to prove the shim got linked. A
>     port that builds against the 10.9 SDK and takes the 10.9 fallback (most of them — e.g. openssh →
>     `gettimeofday`) links **no** shim and must leave `REQUIRE_DEFINED` **empty**. Copying golang's value
>     into such a repo makes the guard demand a shim that isn't there (every binary fails "required symbol
>     not DEFINED"). Decide it from *your* build (do you link a legacy-support shim?), not from the template.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:3 (541–544)

Binding: Finding:  required-symbol-purpose/shared-fix-ownership: upstream MacPorts clock_gettime differs from family-authored backfill; three-tier policy contextual to :4–:9.

> **The golang `REQUIRE_DEFINED='_clock_gettime'` pattern is NOT a precedent for putting our code in
> MacPorts.** `clock_gettime` is defined by the **real upstream** macports-legacy-support, which genuinely
> carries it -- golang just *links* it (now through Recaulk). Our *own* back-fill is a different thing
> (upstream doesn't have it) and needs a different home. Three tiers, in order:

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
