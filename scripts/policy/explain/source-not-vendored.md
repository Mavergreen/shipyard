# source-not-vendored

State: implemented for the consumed source path supplied to the archive
verification operation.

Run `sh scripts/verify-fetched-source.sh --root PRODUCT --pin PATH --method
github-tarball --archive ARCHIVE --tree SOURCE` before applying local patches.
The operation checks the archive against the tracked pin, compares a fresh
extraction with `SOURCE`, and observes whether that exact path contains tracked
checkout files. A tracked source needs a verified immutable vendored directory
and component pin to qualify for the documented exception.

Select the actual source consumed by the build. The report binds its checkout
snapshot, tracked pin, archive digest, and tree digest.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### verifying-the-fetched-upstream-deviation-axis:2 (2081–2082)

Binding: Finding: source-not-vendored/source-verified: fetch upstream at build from pinned tag, not vendored; choose strongest verification available and document choice.

> Upstream source is **fetched by tag at build time, not vendored**. How you verify it depends on what
> upstream publishes — pick the strongest available and note the choice:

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

See `tests/policy-fetched-source-test.sh` for generated, tracked, and declared
vendored source cases.
