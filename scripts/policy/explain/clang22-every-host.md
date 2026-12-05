# clang22-every-host

State: implemented for C and C++ CMake compiler selections and their named LLVM companion tools.

Run `sh scripts/policy/configured-clang-tools.sh VERSION_PIN CLANG_PREFIX CMAKE_CACHE`
after a configure that selects the family Clang. The operation ties Clang and
Clang++ and the cached ar, ranlib, nm, strip and install-name tool to the
selected installed manifest and exact authored release pin. Tool paths must
resolve to executable files in the selected prefix. It catches a host-tool
fallback or a foreign symlink without executing those tools. Coverage of
implicit build subprocesses, other entry points and every product’s adoption
remains separate.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:28 (233–233)

Binding: RequireAppleClang callers are migration leftovers, not implicit approved compiler exceptions.

> | `RequireAppleClang` | enforces Apple `/usr/bin/clang` for a configure that still declares it; every caller is a leftover, not an exception (see "The compiler: clang22 on every host") | assuming the toolchain |

### the-compiler-clang22-on-every-host:2 (277–286)

Binding: Finding: clang22-every-host and no-clt-native: host-specific pinned clang22 and llvm tools, no Xcode/CLT tools; NEW clang-default-config: librecaulk tail before -lSystem, Recaulk-free probes use --no-default-config, never .bin or stripped flags.

> **Products build with clang22 on every host, and nothing a build needs comes from the Command Line
> Tools.** `fetch_clang22.sh` gives the host's clang22: the pinned Linux archive at `/usr/local/mavergreen/clang22` on Linux, `clang22-cross`
> on a modern Mac until clang-22 merges, `clang22` on 10.9. Its `clang.cfg` is part of the compiler: it places
> `librecaulk.a` at the tail of the inputs, before the driver's `-lSystem`, so a Recaulk fix to a 10.9
> function (posix_spawn; pselect in 20261107.1) reaches every product at its next build, with no
> per-product plumbing. A link that must stay Recaulk-free (a toolchain's own test fixtures, a probe)
> passes `--no-default-config` (through rustc, `-C link-arg=--no-default-config`) rather than stripping
> flags or calling the driver's `.bin` directly. clang22's `llvm-*` tools stand in for Xcode's: no `xcrun`, no Command Line Tools
> `ld64`, `libtool`, `ar`, `otool`, `lipo` or `nm`, on any host. This is the step toward a family-owned
> distribution that replaces the Command Line Tools.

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
