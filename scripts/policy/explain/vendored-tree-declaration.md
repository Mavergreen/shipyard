# vendored-tree-declaration

State: implemented in the shared checkout ownership reader.

The checkout and family gates use the same declaration parser and verify each
literal tracked directory against its tracked regular component pin. A missing
directory, absent pin, or invalid TREE_SHA256 fails the declaration. A changed
or unreadable input blocks its result. The immutable-tree rule compares the
complete contents to the declared digest before any scanner can skip a path.

Contract: A vendored:path declaration identifies an unmodified tracked upstream directory, its component and reason. The tracked component version pin has TREE_SHA256 and only its refresh script changes the tree/pin. Invalid tracked-directory or pin declarations fail.

Intended home: `scripts/lib/vendored.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:20 (2655–2662)

Binding: Only declared tracked component-pinned immutable upstream trees qualify for shared scan exclusion. Validate directory/pin declarations, never edit upstream tree, use build-time patch/upstream fix and revisit local-edit need. Foundation ownership-dependent checks block until verified ownership context exists; no guessed exclusion or upstream private-work violation. This is the narrow declared immutable-tree exception to the default source-not-vendored rule.

> **Vendored upstream trees.** `- vendored:<path>: <component>: <reason>` declares `<path>` an
> unmodified upstream tree committed as plain files: pinned by `components/<component>/version`, which
> names its `TREE_SHA256`, and refreshed only by the script that writes that pin. Every gate that scans
> tracked files skips it, through the one helper `scripts/lib/vendored.sh` (comments, host declarations,
> shell portability and each content scan of the family-conventions gate), and that gate fails a
> declaration whose path is not a tracked directory or whose component names no `TREE_SHA256`. A
> vendored file is never edited: a change to upstream goes in a patch applied at build time, or upstream.
> Revisit: a vendored tree needs a local edit.

Run `shipyard-check --root .` to inspect the tracked declarations.
