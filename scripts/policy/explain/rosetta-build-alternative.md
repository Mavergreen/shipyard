# rosetta-build-alternative

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### rosetta-none-ci-included-x86-64-runs-on-10-9:5 (2468–2475)

Binding: Finding: rosetta-build-alternative: replace translated build generator/host tool with arm64-native equal-output alternative, including implicit make execution, and guard it with tests.

> **A build step that runs translated** (an x86_64 code generator, a host tool, a stage-0) has an
> arm64-native alternative that produces the same output; find it. A Rosetta dependency need not spell
> `arch -x86_64` anywhere: an Apple Silicon build whose `make` executes x86_64 host tools it compiled runs them
> translated without saying so where a gate can read. nodejs removed exactly this kind by building its
> gyp host toolset for arm64 (`CC_host`/`CXX_host` set to Apple's clang, the build machine's SDK); V8's
> `mksnapshot` does not execute target code, so its output stayed byte-identical to the native 10.9
> build's. It guards the result with `tests/rosetta-free-test.sh`, as golang does with
> `tests/rosetta-free-guard.sh`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
