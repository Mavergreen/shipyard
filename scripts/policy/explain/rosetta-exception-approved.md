# rosetta-exception-approved

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### rosetta-none-ci-included-x86-64-runs-on-10-9:6 (2493–2499)

Binding: Finding: rosetta-exception-approved: existing use gets scoped reason and exit in INGREDIENTS; test exit guest now, build exit native alternative; new declarations require maintainer explicit approval and why alternatives unavailable.

> **Existing uses are debt, declared until they are gone.** A repo that still runs something
> translated declares it in `INGREDIENTS.md` under `## Conformance deviations` as
> `- rosetta:<scope>: <what runs translated>; exit: <where it moves>`, and check 25 refuses an
> undeclared spelled use. The exit for a test use is the acceptance job's guest, now, not "before macOS
> 28"; the exit for a build use is its arm64-native alternative. A new `rosetta:` declaration is not a
> way to add a use: it needs the maintainer's explicit OK, and its reason names why neither the guest
> nor a native alternative can serve yet.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
