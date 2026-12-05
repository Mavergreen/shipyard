# rosetta-exception-approved

State: the scoped review verifies eligibility against a supplied decision.
The operator retains responsibility for authenticating the maintainer approval.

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

Run `sh scripts/policy/rosetta-exemption-eligibility.sh --root ROOT --base
SHA --revision SHA --path PATH --maintainer LOGIN --maintainer-id ID` to
observe one exact declaration. The check reads the two commits without
executing their code and binds the proposed reason, exit and use-site bytes
to a proposal digest. An unchanged declaration and unchanged scoped source
already present at the baseline do not require a new decision in this scope.
A changed use site requires a fresh decision even if its declaration stayed
the same.

Add `--decision FILE` with a typed policy stream kept outside the repository.
Its five identity records are `scope` set to `rosetta-exemption-decision`,
`proposal-sha256` set to the current proposal digest, `decision` set to
`approve`, and substantive `guest-unavailable` and
`native-alternative-unavailable` reasons. This is a check of supplied
approval evidence and grants no authority to execute translated code.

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
