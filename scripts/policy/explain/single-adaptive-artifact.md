# single-adaptive-artifact

State: implemented for Shipyard's source-planned product package.

Contract: When developer hosts need different variants, ship a single artifact that selects the correct variant automatically; do not ask developers to choose between host-specific artifacts.

Home: `scripts/policy/rules/artifact.sh` and `scripts/check-artifact-conformance.sh`.

Shipyard now packages one registered Sparkle updater app with a universal
executable. macOS selects the native slice when it launches that executable.
The artifact conformance gate requires one Shipyard product package in the
measured distribution. It checks the installer's admitted hosts and the
x86_64 and arm64 slices of the file selected by the app's `CFBundleExecutable`.
Two individually valid packages fail the one-package check. A distribution
with no Shipyard package receives `not-applicable` from this adapter.

The official Shipyard `v1.0.1014` package has one such app and declares
`x86_64,arm64` at installer floor 10.9.5. The selected executable records
10.9 and SDK 10.9 for x86_64, and 11.0 and SDK 11.3 for arm64.
The measured package SHA-256 is
`1a378c84527ba7303ebbc1e18c954bb8a616e9419e9f0cc32a8f88750cd7e1df`.
Other host-adaptive product layouts and native launch evidence remain open.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
