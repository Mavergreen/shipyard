# rosetta-build-alternative

State: implemented for retained same-source generator pairs that have
independently reviewed native execution receipts and the actual output bytes.
The named published Node.js and Go runs still lack a complete pair.

Implementation: `scripts/policy/verify-rosetta-generator-pair.sh`. Tier: runtime.

Run `sh scripts/policy/verify-rosetta-generator-pair.sh SOURCE_COMMIT RECIPE MAVERICKS_DIR MAVERICKS_RECEIPT_SHA256 ARM64_DIR ARM64_RECEIPT_SHA256 NEW_REPORT`.
The two directories each supply `execution.tsv`, `generator`, `output` and
`execution.log`. The caller selects each receipt digest independently. The
receipt records the source commit and snapshot, the retained recipe and the
generator name and argument digest, the generator and output byte hashes, and
the successful exit and log hash. It also identifies the host hardware and
OS and the actual generator's process architecture. The verifier reads the
real generator's executable slice and files, checks native Mavericks and
native arm64 macOS evidence, then compares the actual output hashes. A valid
pair with different bytes reports failure. The controlled test records show
the full frame in `tests/policy-rosetta-generator-pair-test.sh`.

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

At the historical Node.js revision, the guard checks that staged host tool
binaries match the build host when a cross-built tree is present. The public
run inventory has no run for that exact revision, and no retained pair of
`mksnapshot` binaries or generated snapshots was available for readback.
[Historical guard](https://github.com/Mavergreen/nodejs-24/blob/8afbd72d42c76b782db33a4634869c6ac123b474/tests/rosetta-free-test.sh).

The Go `1.27.4-mavericks.33` release provides a separate native-host example.
Its exact workflow builds the x86_64 macOS, arm64 macOS and x86_64 Linux
variants on Ubuntu. The modern macOS job exercises the finished cross
toolchain on Apple Silicon. Published build-info assets 828635761,
828635759 and 828635762 matched their provider digests and identify those
three variants. They contain no retained per-generator outputs for an
arm64 versus Mavericks comparison.
[Go release](https://github.com/Mavergreen/golang-127/releases/tag/1.27.4-mavericks.33),
[exact workflow](https://github.com/Mavergreen/golang-127/blob/a4a99e588b15ff2e80b9596a45d662e9821aecb0/.github/workflows/release.yml).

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
