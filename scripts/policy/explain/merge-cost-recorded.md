# merge-cost-recorded

State: implemented for caller-trusted paired x86_64 build measurements.

Implementation: `scripts/policy/toolchain-build-cost.sh`. Tier: artifact.

Run `toolchain-build-cost.sh CONTROLS BASE_STAGE BASE_RECEIPT AARCH64_STAGE AARCH64_RECEIPT`.
The controls file documents the common source revision, recipe, dependency pins
and build configuration with the AArch64 backend setting omitted. Each build's
independent producer supplies a complete `shipyard-policy/v1` receipt with
these five identity fields.

- `build-controls-sha256` hashes the controls file.
- `runner-identity-sha256` hashes the runner and installed build tools profile.
- `wall-seconds` is the elapsed build time in whole seconds.
- `driver-sha256` hashes the resulting `bin/clang-22`.
- `target-table-sha256` hashes `include/llvm/Config/Targets.def`.

Use complete, clean builds with the same runner and inputs. The adapter binds
the shared controls and both receipts to actual thin x86_64 drivers, reads the
configured targets, and requires the AArch64 backend to be the only target
change. It reports elapsed-time and driver-byte deltas. A build including the
backend passes at exactly 21,600 seconds and fails above that. Size is reported
at every measured verdict. Exit 2 means the pair could not be measured.

The published Clang `22.1.8-mavericks.37` installers supply different host
architectures. Their 89 corresponding Mach-O files under `bin/` total
1,698,148,928 bytes on the x86_64 host slice and 1,752,788,720 bytes on the
arm64 host slice. Neither is a matched AArch64-enabled x86_64 build.
A comparable full build pair has yet to be produced for the published release.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:6 (325–328)

Binding: Finding:  merge-equivalence and merge-cost-recorded: compare installed bin between last pkgs; report backend cost and gate only >6h; build-equivalence compares merged x86_64 to last 10.9-hosted release.

> - **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two
>   pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a
>   report, not a gate, unless it breaks the 6-hour job cap); and `build-equivalence.sh` comparing the
>   merged x86_64 slice with the family's last 10.9-hosted release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
