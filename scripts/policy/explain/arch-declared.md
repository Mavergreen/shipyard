# arch-declared

State: implemented in final artifact conformance. The checker
measures each packaged arm64 slice and matches its installed path to a
reasoned declaration. It records the registered Sparkle updater and
historical modern-smoke exceptions. Workflow and consumer eligibility
have their own policy contracts.

Implementation: `scripts/deviations.sh` and
`scripts/check-artifact-conformance.sh`. Tier: artifact.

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
