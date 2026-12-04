# standalone-install-name

State: implemented. The artifact tier reads the Mach-O install name of each
standalone dylib. A matching declared scope can exempt an absolute name equal
to that dylib’s own package install path. Unused scopes fail across the
release’s archives. Dylib load and rpath findings still fail conformance.

Existing or intended home: `scripts/check-standalone-archive.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:16 (2803–2810)

Binding: Finding:  standalone-install-name: scoped dylib may retain own pkg install path only, not arbitrary install name; loads/rpaths still fail, reject unused/bare/wildcards, revisit Drydock checker.

> - **A dylib whose absolute install name is load-bearing is declared, path by path.**
>   `- standalone-install-name:<glob>: <reason>` lets a matching dylib keep an install name outside the
>   system and `@` prefixes only when that name is the file's own pkg install path, as libcxx22's
>   `libc++abi.1.dylib` keeps `/usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib` so a process loads one
>   libc++abi; any other name still fails. The glob is in pkg terms (`*/libcxx22/lib/libc++abi.1.dylib`)
>   or the archive's own; loads and rpaths stay findings, and unused entries, bare forms and all-wildcard
>   globs fail as `standalone-text`'s do. Revisit: Drydock's C++-runtime checker ships, and the archive
>   check calls it instead.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
