# repository-kind-topic

State: implemented in the explicit remote tier.

The published helper requires exactly one of the supported kind topics in the exact observed set. The organization profile is exempt.

Contract: Require exactly one of toolchain, library, cli, desktop-app, system-extension and build-infrastructure, with the source-defined meanings.

Intended home: `scripts/repo-topics.sh`.

## Choosing a kind

Use these definitions to choose the kind that describes the repository.

> - **Required, exactly one kind topic:** `toolchain` (a compiler, runtime or build tool others build
>   with), `library` (linked into other programs), `cli` (a command a user runs), `desktop-app` (a GUI
>   or menu-bar app), `system-extension` (extends the OS: a kext, filesystem, codec, root certificates,
>   CPU emulation), `build-infrastructure` (the family's own build, packaging, CI and mirror machinery).

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### repository-topics:4 (3792–3795)

Binding: Exactly one source-defined kind topic is mandatory.

The original kind definitions appear under **Choosing a kind** above.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
