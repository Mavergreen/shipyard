# host-parity

State: implemented for the three-host policy enforcement profile comparison.

Implementation: `scripts/policy/host-parity-report.sh`. Tier: runtime.

`scripts/policy/host-parity-report.sh` compares the Linux, Mavericks and
modern Mac policy-host reports from the same checkout. It checks each
platform identity, code and registry digest, and every required suite in the
shared profile catalog. Run it from the exact, clean source checkout using
`--linux LINUX --mavericks MAVERICKS --modern-mac MODERN`. Exit 0 requires
all three complete profiles to pass. An observed failure exits 1 and an
unavailable or invalid report or blocked suite exits 2. Product runtime and
adaptive artifact evidence still need their own measurements.

The published Shipyard `v1.0.1014` points to
`51097cb05cb0c67c2eeef21671e79fadc4d2e564`. The publicly listed run at that
revision has six Ubuntu jobs, including the successful `linux / strict-host`
job. Its two retained artifacts are `shipyard-dist` and `sparkle-key-scan`.
The published run supplies the Linux-side result for that revision. Mavericks
and modern macOS reports from the same revision are still needed for parity.
[Published release run](https://github.com/Mavergreen/shipyard/actions/runs/47465271308),
[strict Linux job](https://github.com/Mavergreen/shipyard/actions/runs/47465271308/job/145500383856).

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:5 (26–36)

Binding: Equal 10.9/modern developer support is a design constraint; when variants differ one artifact chooses the appropriate variant automatically.

> **On-target/off-target parity: developing UNDER Mavericks and developing under modern macOS are
> equally first-class, and a design that degrades either side is rejected on those grounds.** This is a
> standing constraint on designs, not a preference to trade away when one side is cheaper — and the
> cheaper option is usually the one that degrades. It applies wherever a design could serve one kind of
> developer better than the other: what a `.pkg` installs, what a script assumes about its host, which
> box a test can run on, which arch an artifact carries. Where the two genuinely cannot be served by one
> artifact, ship one artifact that decides *for* the developer rather than two that make them choose:
> **choosing wrong is silent**, and the person who chose wrong is the one least able to notice. shipyard's
> own `.pkg` is the worked example — it carries both updater slices and a postinstall that picks by
> hardware, because an x86_64-only updater would be cheaper and match every other family product while
> prompting for Rosetta on Apple Silicon.

### shipyard-consume-its-facilities-never-hand-roll-them:6 (102–105)

Binding: Updater builds with clang22 on all three hosts; package tests use the portable reader and include Linux postinstall/uninstall with STEVEDORE.

>   The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike
>   ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`,
>   `plist`, `payload`), never `pkgutil`, `lsbom` or PlistBuddy, so they run on Linux too.
>   The package test runs in full on Linux, uninstall included: export `STEVEDORE` (from `fetch_stevedore.sh`) and the pkg's postinstall and `$ROOT/usr/local/bin/mavergreen --root "$ROOT" uninstall SHORT` read the manifest with it.

### shipyard-consume-its-facilities-never-hand-roll-them:38 (243–243)

Binding: Shared updater builder configures each arch with clang22 and merges on all three hosts; no per-repo duplicate.

> | `build_updater.sh` | a product's Sparkle updater `.app` from its inputs, per arch with clang22 and merged, on Linux, a modern Mac or 10.9 | a per-repo copy of the per-arch configure and `lipo-merge-tree.sh` merge |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
