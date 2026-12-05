# rosetta-exception-approved

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

Historical source readback found nine scoped declarations in Clang 22 at
`cea05e84deca361cb633c88e6615b8b3f2a7c657`, three in Go 1.26 at
`e01ed1a3e82055ee627595164c44ac24ae8bcd6b`, and two in Pi at
`23c6024d32b01d12c5bb20e7754f52a9af0e573e`. These entries describe the
translated use and its reconsideration in prose. The retained files have no
typed `exit:` field or attributable decision bound to a new declaration.
[Clang 22 ingredients](https://github.com/Mavergreen/clang-22/blob/cea05e84deca361cb633c88e6615b8b3f2a7c657/INGREDIENTS.md),
[Go 1.26 ingredients](https://github.com/Mavergreen/golang-126/blob/e01ed1a3e82055ee627595164c44ac24ae8bcd6b/INGREDIENTS.md),
[Pi ingredients](https://github.com/Mavergreen/pi/blob/23c6024d32b01d12c5bb20e7754f52a9af0e573e/INGREDIENTS.md).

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
