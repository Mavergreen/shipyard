# rosetta-build-alternative

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

Node.js 24's historical Apple Silicon build selected native Apple clang and
clang++ for GYP host tools. The original change records V8's generated
snapshot as byte-identical to its native Mavericks build. Both builds disabled
the separate Node startup snapshot. [Original Node.js build change](https://github.com/Mavergreen/nodejs-24/commit/8afbd72d42c76b782db33a4634869c6ac123b474)

The published `24.23.0-mavericks.1` build uses an Ubuntu host toolset and
passes `--cross-compiling` for the x86_64 Mavericks target. Its exact
`build-info-cross.txt` asset has SHA-256
`3c8bb2f719de204fb9decc6defb00a2282c08da6c62d51c293c11372c6d6b9a2`.
The release build passed the host-agnostic suite and the Mavericks guest
passed its installed-product tests. The run's artifact inventory supplied no
paired native generator binaries or generated outputs for byte comparison.
[Published release](https://github.com/Mavergreen/nodejs-24/releases/tag/24.23.0-mavericks.1),
[exact producer source](https://github.com/Mavergreen/nodejs-24/blob/8753c863ba796ae65986ffe9de2868c5929c9149/build/build.sh),
[release run](https://github.com/Mavergreen/nodejs-24/actions/runs/46804063354).

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### rosetta-none-ci-included-x86-64-runs-on-10-9:5 (2484–2491)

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
