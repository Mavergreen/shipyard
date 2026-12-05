# slim-revisit

State: implemented for selected toolchain observations and retained GitHub
provider terms.

Implementation: `scripts/policy/slim-revisit.sh`. Tier: runtime.

Run `sh scripts/policy/slim-revisit.sh X86_64_STAGE ARM64_STAGE INSTALL_ROOT LIBRARY_NAME HOST_DYLD_LOG TARGET_DYLD_LOG`
with trusted LLVM stages and retained `DYLD_PRINT_LIBRARIES=1` observations.
It records both target sets, the physical managed library each process
selected, and the hashes of the load reports and loaded files. Multiple
distinct paths for the selected library withhold the result. The report has
no authority to change or thin installed files.

Use `slim-revisit.sh --provider BASELINE_DIR CURRENT_DIR [MERGED.pkg]` to
compare dated terms for the same macOS runner label and measure a physical
candidate release package. Each directory contains `provider-source` with
the retained documentation, and a complete `shipyard-policy/v1`
`terms.tsv` with the provider (`github`), observation date, runner label,
availability, USD micros per minute, exclusive release asset limit in bytes,
and the retained source SHA-256. The operator supplies the reviewed values.
A change in availability or rate triggers review. A candidate at or above
the current exclusive byte limit also triggers review. Omitting the
candidate defers only the storage observation. The tool reports conditions
and their evidence without publishing or slimming anything.

The published Python `3.15.2-mavericks.2` interpreter and an independent
embedding program compiled on Mavericks both loaded
`python315/lib/libpython3.15.dylib` under the managed root. The runtime trace
from the interpreter reached the same file through `bin/../lib`. The
interpreter and library SHA-256 values match the published package with
digest `b966e12bede538e2e2a7eb1d80f3c74759f39a6372a1f94421e5d4a677c37e33`.
The Swift `6.4.2-mavericks.5` compiler and compiled output loaded separate
physical copies of `libswiftCore.dylib` under the toolchain and runtime
prefixes. [Published Python release](https://github.com/Mavergreen/python-315/releases/tag/3.15.2-mavericks.2).

The released Clang `22.1.8-mavericks.37` stages declare `X86` on the Intel
side and `AArch64,X86` on the arm64 side. Their separate compressed packages
total 1,526,168,161 bytes. GitHub documents a 2 GiB limit per release asset.
The size and upload feasibility of a merged package remain unmeasured. GitHub
currently lists standard Intel and arm64 macOS runners for public repositories
at no charge, with larger runners billed separately. Runner availability,
queue time and compute cost still need comparison against an accepted
production baseline for this toolchain.
[GitHub release quotas](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases#storage-and-bandwidth-quotas),
[runner availability](https://docs.github.com/en/actions/reference/runners/github-hosted-runners#standard-github-hosted-runners-for-public-repositories),
[runner rates](https://docs.github.com/en/billing/reference/actions-runner-pricing).

The 2026-11-30 GitHub documentation snapshot and the 2026-12-05
documentation both offer the standard public `macos-26` runner at zero
cost, with release assets required to be below 2 GiB. The published adaptive
Shipyard `v1.0.1014` package measures 7,032,740 bytes and is below that limit.
The same terms review defers the Clang storage result while the merged
Clang candidate is unavailable.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:14 (360–362)

Binding: Finding:  slim-revisit: preserve four triggers host/target inseparability, macOS runner economics, divergent target sets, release pkg storage limits.

> **Revisit when** a product's host and target files share paths so that no glob separates them (the
> slimming rule); GitHub changes macOS runner availability or pricing; a toolchain's slices cannot share
> a target set; or storage limits bite on per-release pkgs.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
