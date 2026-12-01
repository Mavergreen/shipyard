# single-adaptive-artifact

State: planned; no executable enforcement is claimed.

Contract: When developer hosts need different variants, ship a single artifact that selects the correct variant automatically; do not ask developers to choose between host-specific artifacts.

Intended home: `scripts/stage_product.sh`.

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
