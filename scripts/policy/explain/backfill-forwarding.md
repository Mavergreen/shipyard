# backfill-forwarding

State: implemented for the generated forwarding inventory in the released
Recaulk `20261201.1` static archive.

Run `sh scripts/policy/recaulk-forwarding.sh CLANG22_PREFIX LIBRECAULK_A
FORWARD_LIST IMAGE_LOCAL_DECLARATION` with the released archive, regenerated
`forward/symbols.txt`, and the tagged `build/image-local-backfills.txt`.
The verifier checks the pinned bytes, then reads the archive members, symbol
visibility and Mach-O relocations. Each of the 145 public and two private
trampolines has a definition, a slot, a direct resolver branch relocation and
a reference to its independently defined fallback. The shared resolver has
branch relocations for system lookup and host-version detection.

The list was reproduced from tag `20261201.1` with the pinned 10.9 SDK and
MacPorts input and compared to `librecaulk.a` from the published package. The
same archive bytes came out of the retained native stage. This measurement
covers linked forwarding structure. Upstream offers, upstream acceptance and
observed per-API behavior remain distinct evidence.
[Exact forwarding source](https://github.com/Mavergreen/recaulk/blob/1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb/build/forward-set.sh),
[published package](https://github.com/Mavergreen/recaulk/releases/tag/20261201.1).

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:4 (546–549)

Binding: Finding:  backfill-forwarding/shared-fix-ownership: first offer generally useful C symbol backfill upstream MacPorts; accepted fix propagates via Recaulk ingredient bump.

> 1. **Offer it to the real upstream** -- `github.com/macports/macports-legacy-support` (the MacPorts
>    project). This is the only true "upstreaming"; if accepted it reaches the whole family through the
>    normal Recaulk ingredient bump, zero family maintenance. Best for a genuinely-general C
>    symbol back-fill.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:8 (560–566)

Binding: Finding:  backfill-forwarding: forward to system where available, exclude header-inline and data symbols; NEW backfill-api-behavior: match documented real API; build-equivalence and clang22-every-host for Recaulk cross-host bytes; NEW recaulk-clang-cycle-break: exclude clang22 pin from declared state and repackage trigger to prevent reciprocal releases.

>    Every back-fill defers to the system's implementation when the running macOS has one, through a
>    generated forwarding layer, so a back-fill source holds only the 10.9 implementation; header-inline
>    functions and data symbols are not forwarded. A back-fill matches the real API's documented behaviour;
>    a deviation is a bug. Recaulk builds with clang22 and the pinned SDK, and its Linux and native 10.9
>    builds are byte-identical. clang-22 ships Recaulk, so Recaulk keeps its clang22 pin out of its declared
>    state and its repackage trigger: a clang22 bump reaches Recaulk at its next release for another
>    reason, and the two never release each other.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
