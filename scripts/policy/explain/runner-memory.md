# runner-memory

State: implemented as a read-only observation before a repeat Linux build.
`cargo-env.sh --runner-memory` takes the observed job outcome. A clear job or
another host is outside the recipe. An unknown Linux outcome blocks the
observation. For an OOM retry, the caller prepares the runner, then passes its
dedicated swap path and actual build root. The operation verifies active swap
capacity from `/proc/swaps` and a writable build directory under `/mnt`. Selecting
unused runner software to remove and establishing that the job ran out of
memory remain with the caller.

Existing or intended home: `scripts/cargo-env.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-rust-product-builds-on-linux:13 (1230–1233)

Binding: Finding: runner-memory: Linux OOM job adds 8 GB swap on a unique /mnt path and uses /mnt build root after removing unused runner material; recommended for large builds, conditional on memory pressure.

> **A Linux job that runs out of memory adds swap and builds on `/mnt`** (recommended, for a big Rust
> build on `ubuntu-latest` especially). After a step that removes what the runner preinstalls and the
> build does not use, it adds 8 GB of swap on `/mnt` at a path of its own (the image may already run a
> swapfile at `/mnt/swapfile`) and puts the build root there, in place of the "Build out of tree" step:

### a-rust-product-builds-on-linux:15 (1244–1245)

Binding: Finding: runner-memory: revisit on sufficient Linux runner memory, shared replacement action, or demonstrated better family recipe.

> **Revisit when** GitHub's Linux runners have enough memory for the family's largest Rust build, a
> shared shipyard action replaces this recipe, or a family workflow proves a different recipe.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
