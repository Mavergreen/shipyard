# upstream-pin

State: implemented for checkout version schemes that consume the default root
`UPSTREAM_VERSION`. The check binds the tracked declaration to a regular
tracked file containing one bare version and verifies it through the shared
`upstream_version` reader. A port with a tracked derivation hook has a separate
source obligation. Custom upstream paths are declared by versioning and fall
outside this root-pin rule.

Ordinary family conventions uses the same predicate for declared port and
counter schemes that use the default root pin. It binds the named Git index
entries and observed working bytes. Custom upstream paths retain their
existing route.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:21 (872–873)

Binding: Finding:  upstream-pin: committed bare UPSTREAM_VERSION without v, Renovate edits, read through upstream_version helper.

> - **`UPSTREAM_VERSION`** — committed, bare (`1.4.2`, no `v`), Renovate-edits it. Read by `build/lib.sh`'s
>   `upstream_version()`.

### new-project-checklist:4 (3821–3823)

Binding: Finding:  version-scheme/upstream-pin/version-untracked/working-files-private: declare version scheme, bare upstream pin, ignore /VERSION and private superpowers/idea.

> 3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning");
>    `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27;
>    see "Where superpowers working files go").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
