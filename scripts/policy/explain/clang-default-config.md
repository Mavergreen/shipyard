# clang-default-config

State: implemented by `scripts/policy/clang-default-config.sh`.

The check reads actual x86_64 Mavericks link plans from both pinned driver
entry points. A normal plan must place `librecaulk.a` after the object and
before `-lSystem`. The same probe with `--no-default-config` must omit
both Recaulk archives. Both profiles use the delivered driver entry point.
The strict host fixture verifies these plans without running the linker.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

See `tests/policy-clang-default-config-test.sh` for the native and Linux check.
