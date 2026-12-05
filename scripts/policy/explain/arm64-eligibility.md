# arm64-eligibility

State: implemented for the CMake bin declaration and a direct Apple Silicon CI consumer that builds for Mavericks.

Contract: An arm64 declaration names actual CI or developer work producing, testing or investigating Mavericks artifacts; a library needs a real arm64 consumer. Reject speculative universal-by-default plans, and correct their specifications.

Run `scripts/policy/arm64-cmake-use.sh CMAKE_ROOT CONSUMER_ROOT WORKFLOW`
for an evidence report. The operation checks the scoped CMake declaration
and requires the same consumer job to check out its own source, install the
family CMake, configure the shared Mavericks x86_64 preset and build it on
a macos-26 runner. The checkout, preset assignments and workflow are read
without running their commands. The result identifies the exact package
declaration, consumer preset and workflow input by digest.

The CMake declaration at `d4ad7ed054800ee6141be653a9eaa9cbfd8f3ec0` and
the Codex CLI package build at `a6c4bb4b47d5b40e1da5849485054b073f495ee6`
supply the reviewed positive route. It models the direct CMake tool case.
Other tools, actual library consumers, local development uses and proof
that a particular GitHub job ran require their own evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:6 (38–52)

Binding: Default x86_64; require meaningful install-path scope and eligible consumer reason for arm64, reject wildcard-only declarations, preserve the updater exception, and require modern-smoke/publish dependency or the declared pure-Go Linux proof.

> **x86_64 by default; arm64 only with a reason.** A product exists for Mavericks, so it ships x86_64
> only. An arm64 slice is a deviation, declared in `INGREDIENTS.md` as `- arm64:<glob>: <reason>`, and
> it is warranted only when the thing is used in CI or by developers to produce, test or investigate
> Mavericks artifacts: a toolchain, cmake, shipyard's own updater, the static half of a
> reverse-engineering tool. The reason names that use. A library gets an arm64 slice only for a real
> arm64 consumer, never speculatively. Parity is about *developers'* tools, not about shipping Mavericks
> products for Apple Silicon. A product spec that plans a universal build without such a reason is
> following a retired direction (universal-by-default never landed); correct the spec.
> The glob is matched against the install path in the pkg (`usr/local/mavergreen/cmake/bin/*`), never a
> build script's path; a bare `- arm64: <reason>`, or a glob of nothing but wildcards, is refused.
> Conformance fails a pkg whose Mach-O carries an arm64 slice that no declaration covers; the Sparkle
> updater's slices are exempt (only the registry's updater bundle, where the registry derives one). A repo that declares one has a `modern-smoke` job in
> `release.yml`, on a `macos-*` runner, that runs the arm64 slice and that publish needs (check 37).
> A pure-Go arm64 slice is declared `- arm64-pure-go:<glob>: <reason>` instead, and conformance proves it
> on Linux in place of the job (see "Pure-Go arm64 slices are proven on Linux", below).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
