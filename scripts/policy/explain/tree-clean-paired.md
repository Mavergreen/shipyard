# tree-clean-paired

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert-tree-clean.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:27 (470–474)

Binding: Finding:  tree-clean-paired: assert-tree-clean compares tree before and after independent of build mechanism; presets alone do not enforce cleanliness.

> - **`scripts/assert-tree-clean.sh` is what actually enforces this**, not the presets
>   themselves. It asks only what the source tree looks like before and after a build —
>   never how the build was run — so it holds for CMake, make, a shell script, or a
>   build system nobody has invented yet. A check that named specific build mechanisms
>   would exempt every new one by default; this one cannot be outgrown that way.

### family-conventions-checked-not-just-written-down:77 (3567–3568)

Binding: Finding:  tree-clean-paired: CI builds call assert-tree-clean --record before and bare after.

> **19. A repo whose CI builds must CALL the out-of-tree assertion.** `--record` before the build,
> a bare call after it:

### family-conventions-checked-not-just-written-down:79 (3576–3584)

Binding: Finding:  tree-clean-paired: compare source tree after build independent of build mechanism; no baseline uses stricter untracked/ignored check and says so.

> The assertion asks what the source tree looks like **after** a build, never how the build ran, so
> one mechanism covers all six build shapes in this family and a build system nobody has invented
> yet. The check requires the *call*, not a build location, and that is the whole point: the design
> it replaced inspected `CMakePresets.json`'s `binaryDir`, which would have silently exempted
> `clang` and `golang` — the two repos with the most in-tree build references — because they build
> from shell scripts, and would have exempted by default any future repo using meson, cargo or a
> Dockerfile. **Exempt-by-default is the opposite of a convention.** Forgetting `--record` makes the
> assertion *stricter*, not weaker: with no manifest it falls back to "nothing untracked or ignored
> may exist outside the allowlist" and says so.

### family-conventions-checked-not-just-written-down:80 (3586–3589)

Binding: Finding:  tree-clean-paired: check actual calls for both record and assertion, names/comments alone do not count; record alone cannot fail.

> Both halves are required, and the gate checks for both: `--record` on its own returns 0
> unconditionally, so a repo that calls only that half has adopted the half of the contract that can
> never fail. The gate matches the call *shape*, so a step name or a trailing comment that merely
> spells `assert-tree-clean.sh` does not count as having called it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
