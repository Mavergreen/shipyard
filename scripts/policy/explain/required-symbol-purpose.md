# required-symbol-purpose

State: implemented for the packaged native Go 1.27 toolchain.

The shared artifact gate selects the registered native `go127` package. Its
`go` and `gofmt` must call the Recaulk definition in their own packaged
`lib/librecaulk.a`. This measured scope covers the native package's two
entry points. Other callers or providers need their own source binding.

The guard can check whether a named definition is present. Evidence about a
symbol's purpose also needs a measured caller and its actual linked provider.
On Mavericks 10.9.5, the installed Go 1.27.4-mavericks.31 toolchain built and
ran a pure Go wall-clock probe. Its runtime trampoline directly calls
`_clock_gettime`, which the linked Recaulk archive defines.

For a direct x86_64 Mach-O call, run `scripts/policy/required-symbol-purpose.sh
CLANG22_PREFIX BINARY CALLER SYMBOL ARCHIVE MEMBER`. It checks the caller's
direct instruction, compares the linked definition with the selected
archive member, and verifies the supported relocation targets. The Go probe
and the installed `go` and `gofmt` passed with
`_runtime.walltime_trampoline.abi0`, `_clock_gettime` and `fwd-42.o`.
The same proof passed on both binaries in the published native Go
`1.27.4-mavericks.33` package, SHA-256
`5d975677d3bddaddec5f005c5c0d15bf88e7e7cf3674ec0ccd19716db1b64ce9`.

The published OpenSSH release `10.6p2-mavericks.16` was built from
`0665f2a26d0f88a4e687f6ce8157812f241f66a2`. Its `ssh` imports
`_gettimeofday` and its `_monotime_ts` also directly calls the linked Recaulk
`_clock_gettime`. The released `tests/compat-guard.sh` still describes the
fallback-only behavior. The inspected package SHA-256 is
`111863a3138fb6a8c14748122ced1ccf09e44dec1c5174e88be875d4f8cfd8c8`.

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
