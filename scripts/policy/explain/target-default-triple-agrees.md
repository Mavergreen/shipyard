# target-default-triple-agrees

State: implemented for the supplied Clang 22 C and C++ drivers on the test
host. The shared compiler check verifies their effective x86_64 macOS 10.9
triples and the Mach-O objects they emit, with the installed configuration
and with `--no-default-config`. The probe leaves the target unspecified.
The check records a verdict for the executable toolchain supplied by the
caller. Other language defaults remain part of `target-default`.

Home: `scripts/policy/clang-default-config.sh`. Tier: operation.
Fixture: `tests/policy-clang-default-config-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:2 (302–306)

Binding: Finding:  target-default: every host/entry point defaults 10.9 x86_64, explicit target for host; NEW target-default-triple-agrees: built-in triple matches cfg even without default config; revisit modern-Mac main consumer.

> **With no target named, every host slice and every entry point yields 10.9 x86_64; building for the
> host needs an explicit target.** Entry points are the cfgs, the built-in default triple, go.env, rust's
> default target and swift's default, on Linux, a modern Mac and 10.9 alike. The built-in triple matches
> the cfgs, so `--no-default-config` changes nothing about the target. **Revisit when** a family
> consumer's main product is a modern-Mac binary.

Clang can spell the driver target differently before resolving it. The check
compares the canonical effective compiler target and verifies the resulting
object header.
