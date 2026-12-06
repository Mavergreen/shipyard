# tree-clean-paired

State: implemented for reviewed build operations in source-bound local workflow graphs.

Runner: `scripts/policy/workflow/graph.sh`. Tier: operation.

Run the native graph on the verified closure and explicit scenario facts.

```sh
sh scripts/policy/workflow/model.sh graph --root ROOT --snapshot SNAPSHOT \
  --entry .github/workflows/ci.yml --closure CLOSURE --contexts CONTEXTS \
  --scope tree-clean-paired --contracts TRACKED_ROLE_INDEX --out NEW_REPORT
```

Every reviewed build must appear in a successful scenario. A selected build
requires a successful `assert-tree-clean.sh --record` in its own checkout
and job instance. Successful jobs must run the bare assertion after the
build, before another baseline can replace it. A direct script call is
bound to the tracked Shipyard helper. The installed form requires the shared
install action to have succeeded earlier in the same job. Unresolved
reusable workflows, opaque build actions without a source-root contract
and unsupported checkout paths block the proof.

The ordinary family gate also detects an inverted authored sequence in a
simple Ubuntu job. It recognizes a root checkout and shared install followed
by one direct tree record, one `shipyard-cmake --build` and one assertion
through `SHIPYARD_SCRIPTS`. Conditional steps, other working directories and
ambiguous role sets remain outside this ordering check. The reviewed graph
establishes which operations run and whether they succeed.

The ordinary gate requires actual calls for the record and assertion. Step
names and trailing comments do not satisfy either. The assertion accepts
the build's effect on source paths as input regardless of build system.
Recording needs a writable manifest location. When no baseline exists,
the assertion identifies that fallback in its diagnostic and counts each
untracked or ignored path outside the committed allowlist.

Evidence: `tests/policy-tree-clean-paired-test.sh` includes the production
Linux host workflow and tests missing and misplaced assertions.
`tests/assert-tree-clean-test.sh` exercises the runtime comparison of
tracked, untracked and ignored paths.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:27 (475–479)

Binding: Finding:  tree-clean-paired: assert-tree-clean compares tree before and after independent of build mechanism; presets alone do not enforce cleanliness.

> - **`scripts/assert-tree-clean.sh` is what actually enforces this**, not the presets
>   themselves. It asks only what the source tree looks like before and after a build —
>   never how the build was run — so it holds for CMake, make, a shell script, or a
>   build system nobody has invented yet. A check that named specific build mechanisms
>   would exempt every new one by default; this one cannot be outgrown that way.

### family-conventions-checked-not-just-written-down:77 (3599–3600)

Binding: Finding:  tree-clean-paired: CI builds call assert-tree-clean --record before and bare after.

> **19. A repo whose CI builds must CALL the out-of-tree assertion.** `--record` before the build,
> a bare call after it:

### family-conventions-checked-not-just-written-down:79 (3608–3616)

Historical source excerpt.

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

### family-conventions-checked-not-just-written-down:80 (3618–3621)

Historical source excerpt.

The historical wording below predates the missing-manifest-parent fixture.
Recording can fail while saving the baseline. The after-build invocation
performs the comparison.

Binding: Finding:  tree-clean-paired: check actual calls for both record and assertion, names/comments alone do not count; record alone cannot fail.

> Both halves are required, and the gate checks for both: `--record` on its own returns 0
> unconditionally, so a repo that calls only that half has adopted the half of the contract that can
> never fail. The gate matches the call *shape*, so a step name or a trailing comment that merely
> spells `assert-tree-clean.sh` does not count as having called it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
