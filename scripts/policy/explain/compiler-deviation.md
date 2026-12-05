# compiler-deviation

State: implemented. Tier: checkout.

The native policy reader checks tracked authored shell, workflow and CMake
command sources for explicit selection of system Clang. This includes direct
`/usr/bin/clang` and `clang++` invocations, literal compiler assignments and
CMake definitions, `xcrun` lookups or invocations, and
`include(RequireAppleClang)`. A match requires exactly one
`apple-clang:<path>` deviation in the frozen `INGREDIENTS.md` with a reason
and an exit clause. A source comment tagged `# spec:` or `# platform:` must
cite that same scoped deviation. The canonical Shipyard `Mavericks.cmake`
module may expose the legacy opt-in; callers still need their own deviation.
This check measures explicit source selection. Host compiler discovery and
dynamically constructed command arguments have separate evidence requirements.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:28 (233–233)

Binding: RequireAppleClang callers are migration leftovers, not implicit approved compiler exceptions.

> | `RequireAppleClang` | enforces Apple `/usr/bin/clang` for a configure that still declares it; every caller is a leftover, not an exception (see "The compiler: clang22 on every host") | assuming the toolchain |

### the-compiler-clang22-on-every-host:4 (295–298)

Binding: Finding: compiler-deviation: Apple clang only when clang22 cannot, declare in INGREDIENTS, comment reason and shared retirement fix; existing uses are not precedents.

> **Apple's clang is a declared deviation, never a default.** `/usr/bin/clang`, AppleClang, or a configure
> that keeps `RequireAppleClang`, is allowed only where clang22 cannot do the job. Its comment names that
> reason and the shared fix that would retire it, and INGREDIENTS.md declares it. The products that use it
> today are leftovers from before this rule, queued to move, not exceptions to copy.

### sparkle-updater:10 (2193–2196)

Binding: Finding: updater-clang22/compiler-deviation: use matching installed Mac toolchain; updater-only configure disables RequireAppleClang before include while other callers retain gate, one configure per arch.

>   - Either Mac: an installed `clang22-cross` (`clang22` on 10.9) at the pinned release.
>   An updater-only configure sets `MAVERICKS_REQUIRE_APPLECLANG OFF` before `include(Mavericks)`. The
>   AppleClang gate is per configure, not per target, and it stays for every other caller. Configure once
>   per arch through `MavericksToolchain.cmake` with:

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
