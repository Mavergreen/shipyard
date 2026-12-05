# policy-backlog-local

State: implemented for the committed consolidation backlog.

The stable task IDs and landing states live in
`scripts/policy/consolidation-backlog.tsv`. Review a proposed change with
`sh scripts/policy/consolidation-backlog.sh ROOT BASE HEAD [LANDED_TASK ...]`.
A published task cannot disappear or reopen after completion. When a reviewed
change lands a task, list that ID in the review invocation. Its state must be
landed and its evidence must be readable in the same proposed commit. New
landing states are checked for tracked evidence even when the caller gave no
task IDs. The operation reports exact base and proposed commits while the
reviewer names which family increment the change completes.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:4 (18–24)

Binding: Route fixes to their shared/upstream home, not sideways; scope local debt to the shared fix that retires it; record family-actionable work where the family will act.

> **Each product leaves Mavericks easier to target than it found it.** Mavergreen is not only making
> things for Mavericks; it is making it systematically, incrementally and persistently easier to make
> things for Mavericks. A fix a product needed goes *up* into a shared home — shipyard, Recaulk, the
> toolchains, or upstream itself — never *sideways* into the next repo. A per-repo workaround is debt:
> declare it as a deviation whose reason names the shared fix that would retire it. When work hits
> something hard, record it where the family will act on it (shipyard's queue, or a spec), not only in
> the product's own notes.

### consolidation-backlog:2 (3930–3933)

Binding: Finding:  policy-backlog-local: when landing a listed shared consolidation increment strike it in durable list; do not silently drop work.

> The family is mid-consolidation: each item below replaces per-repo machinery with one shared
> implementation. The detailed spec was a superpowers working file, kept only in the maintainer's
> untracked checkout, so this list is the durable half. **When you land one, strike
> it here.** A silently dropped increment is how the family drifted in the first place.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
